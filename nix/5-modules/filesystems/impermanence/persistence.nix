# Impermanence #######################################################################################################################################
#
# Wipes root and home back to blank at every boot, so only what is bind-mounted out of /persistent survives. The rollback itself is backend specific
# and lives beside this file; this holds the switch and the system paths every host persists.
#
# The blank snapshots the rollback returns to are taken by the layout at partitioning time, so a host can turn this on later without reformatting.
#

{ config, lib, ... }:
let
    cfg = config.technet.filesystems.impermanence;
in
{
    options.technet.filesystems.impermanence.enable =
        lib.mkEnableOption "wiping root and home at every boot";

    config = lib.mkIf cfg.enable {
        assertions = [
            {
                assertion = config.technet.filesystems.root.backend != null;
                message = "technet.filesystems.impermanence needs technet.filesystems.root.backend: the rollback is implemented per backend.";
            }
        ];

        environment.persistence."/persistent" = {
            hideMounts = true;
            directories = [
                "/var/lib/nixos"
                "/var/log"
                "/var/lib/systemd/timers" # Persistent= timer stamps; without them every reboot counts as a missed run and each such timer fires at boot
                "/var/lib/systemd/timesync" # timesyncd's clock file, whose mtime is the floor the clock starts from on a host whose RTC did not keep time
            ];
            files = [
                {
                    file = "/etc/machine-id";
                    parentDirectory.mode = "0755";
                }
            ];
        };
    };
}
