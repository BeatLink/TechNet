# Mission Center #####################################################################################################################################

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.system.missionCenter;
in
{
    options.technet.apps.system.missionCenter.enable =
        lib.mkEnableOption "Mission Center system monitor with nethogs and RAPL access";

    config = lib.mkIf cfg.enable {
        technet.desktop.dconf.roots = [ ./dconf ];

        security.wrappers.nethogs = {
            source = "${pkgs.nethogs}/bin/nethogs";
            capabilities = "cap_net_admin,cap_net_raw,cap_dac_read_search,cap_sys_ptrace+ep";
            owner = "root";
            group = "root";
        };

        services.udev.extraRules = ''
            SUBSYSTEM=="powercap", KERNEL=="intel-rapl*", RUN+="${pkgs.coreutils}/bin/chgrp wheel /sys/%p/energy_uj", RUN+="${pkgs.coreutils}/bin/chmod g+r /sys/%p/energy_uj"
        '';

        home-manager.users.beatlink.home = {
            packages = [ pkgs.mission-center ];
            persistence."/Storage/Apps/System/Mission-Center".directories = [
                ".config/MissionCenter"
                ".local/share/MissionCenter"
            ];
        };
    };
}
