# Shell Aliases ######################################################################################################################################
#
# The same aliases for every shell user: listing, Nix housekeeping, and one per host with an SSH host key, named after it.
#

{
    config,
    lib,
    technetHosts,
    ...
}:
let
    cfg = config.technet.apps.shell;

    rebuild = "sudo nixos-rebuild switch --refresh --flake ${config.technet.system.nix.flake}"; # The published flake, since a host has no checkout
    purge = "sudo nix-collect-garbage -d";

    hostAliases = lib.mapAttrs' (
        name: _: lib.nameValuePair (lib.toLower name) "ssh ${lib.toLower name}.technet"
    ) (lib.filterAttrs (_: host: host.ssh.hostKey != null) technetHosts);
in
{
    options.technet.apps.shell.aliases.enable =
        lib.mkEnableOption "the TechNet shell aliases for every shell user";

    config = lib.mkIf cfg.aliases.enable {
        home-manager.users = lib.genAttrs cfg.users (_: {
            programs.bash.shellAliases = hostAliases // {
                upgrade = rebuild;
                nixos-upgrade-local = rebuild;
                inherit purge;
                nixos-purge = purge;

                l = "ls";
                ll = "ls -alF";
                la = "ls -la";
                lt = "tree -a";

                pyclean = "find . -type d -name __pycache__ -prune -exec rm -rf {} +";
            };
        });
    };
}
