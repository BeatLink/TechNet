# Borg Server ########################################################################################################################################
#
# The receiving end of the network's backups. Every X-Backups repository another host declares at ssh://borg@<this host>.technet/<path>
# becomes a repository here at <path>, named after that host and authorised only for its own borg key, so borg authenticates as the source
# host and X-Backups never holds write credentials to a backup repository.
#

{
    config,
    lib,
    technetHosts,
    ...
}:
let
    cfg = config.technet.services.borgServer;

    prefix = "ssh://borg@${lib.toLower config.networking.hostName}.technet";

    repos = lib.concatMapAttrs (
        name: host:
        lib.optionalAttrs (host.borg.publicKey != null) (
            lib.concatMapAttrs (
                _: repository:
                lib.optionalAttrs (lib.hasPrefix "${prefix}/" repository.repo) {
                    ${lib.toLower name} = {
                        authorizedKeys = [ host.borg.publicKey ];
                        path = lib.removePrefix prefix repository.repo;
                        group = "borg";
                    };
                }
            ) host.xBackups.repositories
        )
    ) technetHosts;

    ownership = {
        user = "borg";
        group = "borg";
        mode = "0750";
    };

    # Parent directories must be root-owned so systemd-tmpfiles does not skip the borg-owned repo rules beneath them
    repoParents = lib.listToAttrs (
        map (dir: {
            name = dir;
            value.d = {
                user = "root";
                group = "root";
                mode = "0755";
            };
        }) (lib.unique (map (repo: dirOf repo.path) (lib.attrValues repos)))
    );
in
{
    options.technet.services.borgServer = {
        enable = lib.mkEnableOption "borg repositories for every host whose X-Backups repositories point here";

        root = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Directory owning every repository, created and chowned as a whole; null chowns each repository on its own.";
        };
    };

    config = lib.mkIf cfg.enable {
        technet.filesystems.storage.dependents = map (name: "borgbackup-repo-${name}") (
            builtins.attrNames config.services.borgbackup.repos
        );

        users.users.borg.uid = 998;
        users.groups.borg.gid = 978;
        services.borgbackup.repos = repos;

        systemd.tmpfiles.settings."Borg-Server" =
            if cfg.root != null then
                {
                    ${cfg.root} = {
                        d = ownership;
                        Z = ownership;
                    };
                }
            else
                repoParents // lib.mapAttrs' (_: repo: lib.nameValuePair repo.path { Z = ownership; }) repos;
    };
}
