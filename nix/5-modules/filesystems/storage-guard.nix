# Storage Guard ######################################################################################################################################
#
# Keeps services off the root drive when /Storage is missing: each dependent is bound to the mount, so it fails rather than writing into the empty
# mountpoint. Deferring the /Storage tmpfiles rules to their own unit keeps boot and switch from creating that folder tree on the root drive too.
#

{ config, lib, ... }:
let
    cfg = config.technet.filesystems.storage;
    tmpfiles = "${config.systemd.package}/bin/systemd-tmpfiles";

    # Home Manager persistence directories under /Storage, which impermanence creates with the user's ownership only at activation. When /Storage
    # mounts after activation, systemd creates each bind mount's missing source as root instead, and the user cannot write to it.
    homePersistenceDirs = lib.flatten (
        lib.mapAttrsToList (
            _: hmUser:
            map (root: lib.filter (dir: lib.hasPrefix "/Storage/" dir.persistentStoragePath) root.directories) (
                lib.filter (root: root.enable) (lib.attrValues (hmUser.home.persistence or { }))
            )
        ) (config.home-manager.users or { })
    );

    # The folders from the user's home down to a persistence directory's parent; impermanence copies their owner onto the home itself at each switch.
    homeParents =
        dir:
        let
            home = config.users.users.${dir.user}.home;
            below = lib.filter (part: part != "") (lib.splitString "/" (lib.removePrefix home dir.dirPath));
        in
        lib.optionals (lib.hasPrefix "${home}/" dir.dirPath) (
            lib.genList (n: {
                path = lib.concatStringsSep "/" ([ "${dir.persistentStoragePath}${home}" ] ++ lib.take n below);
                mode = if n == 0 then "0700" else "0755";
                inherit (dir) user;
            }) (lib.length below)
        );
in
{
    options.technet.filesystems.storage = {
        dependents = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            description = "Services, without the .service suffix, that keep state under /Storage and must not start without it.";
        };

        deferTmpfiles.enable = lib.mkEnableOption "the /Storage tmpfiles rules applied by a unit that waits for the mount";
    };

    config = lib.mkMerge [
        {
            systemd.services =
                lib.genAttrs (cfg.dependents ++ lib.optional cfg.deferTmpfiles.enable "storage-directories")
                    (_: {
                        unitConfig.RequiresMountsFor = [ "/Storage" ];
                    });
        }

        (lib.mkIf cfg.deferTmpfiles.enable {
            systemd.services = {
                systemd-tmpfiles-setup.serviceConfig.ExecStart = [
                    ""
                    "${tmpfiles} --create --remove --boot --exclude-prefix=/dev --exclude-prefix=/Storage"
                ];
                systemd-tmpfiles-resetup.serviceConfig.ExecStart = [
                    ""
                    "${tmpfiles} --create --remove --exclude-prefix=/dev --exclude-prefix=/Storage"
                ];

                storage-directories = {
                    description = "Create the folder structure under /Storage";
                    wantedBy = [ "multi-user.target" ];
                    before = map (unit: "${unit}.service") cfg.dependents;
                    serviceConfig = {
                        Type = "oneshot";
                        ExecStart = "${tmpfiles} --create --prefix=/Storage";
                    };
                };
            };

            systemd.tmpfiles.settings."Home-Persistence-Parents" = lib.listToAttrs (
                map (
                    parent:
                    lib.nameValuePair parent.path {
                        d = {
                            inherit (parent) user mode;
                            group = config.users.users.${parent.user}.group;
                        };
                    }
                ) (lib.concatMap homeParents homePersistenceDirs)
            );

            systemd.tmpfiles.settings."Home-Persistence" = lib.listToAttrs (
                map (
                    dir:
                    lib.nameValuePair "${dir.persistentStoragePath}${dir.dirPath}" {
                        d = {
                            inherit (dir) user mode;
                            group = if dir.group == null then config.users.users.${dir.user}.group else dir.group;
                        };
                    }
                ) homePersistenceDirs
            );
        })
    ];
}
