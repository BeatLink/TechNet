# Storage Guard ######################################################################################################################################
#
# Keeps services off the root drive when /Storage is missing: each dependent is bound to the mount, so it fails rather than writing into the empty
# mountpoint. Deferring the /Storage tmpfiles rules to their own unit keeps boot and switch from creating that folder tree on the root drive too.
#

{ config, lib, ... }:
let
    cfg = config.technet.filesystems.storage;
    tmpfiles = "${config.systemd.package}/bin/systemd-tmpfiles";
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
        })
    ];
}
