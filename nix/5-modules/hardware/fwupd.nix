# Firmware Updates ###################################################################################################################################
#
# Runs fwupd and refreshes it on boot, with a weekly timer that applies whatever updates are available.
#

{
    config,
    lib,
    pkgs,
    ...
}:
{
    options.technet.hardware.fwupd.enable =
        lib.mkEnableOption "fwupd with a weekly automatic firmware update";

    config = lib.mkIf config.technet.hardware.fwupd.enable {
        users.users."fwupd-refresh".uid = 994;
        users.groups."fwupd-refresh".gid = 994;
        services.fwupd.enable = true;

        systemd = {
            services = {
                fwupd = {
                    after = [ "polkit.service" ]; # Without this fwupd races polkit on activation and fails the whole rebuild
                    wants = [ "polkit.service" ];
                };

                fwupd-refresh = {
                    after = [ "fwupd.service" ];
                    wants = [ "fwupd.service" ];
                };

                fwupd-auto-update = {
                    script = ''
                        ${pkgs.fwupd}/bin/fwupdmgr refresh --force
                        ${pkgs.fwupd}/bin/fwupdmgr update
                    '';
                    serviceConfig.Type = "oneshot";
                };
            };

            timers = {
                fwupd-refresh.timerConfig = {
                    Persistent = false;
                    OnBootSec = "15min";
                };

                fwupd-auto-update = {
                    wantedBy = [ "timers.target" ];
                    timerConfig = {
                        OnCalendar = "weekly";
                        Persistent = true;
                    };
                };
            };
        };
    };
}
