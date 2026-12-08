# Thunderbird ########################################################################################################################################

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.comms.thunderbird;
in
{
    options.technet.apps.comms.thunderbird.enable = lib.mkEnableOption "Thunderbird mail client";

    config = lib.mkIf cfg.enable {
        home-manager.users.beatlink.home = {
            packages = [ pkgs.thunderbird ];
            persistence."/Storage/Apps/Comms/Thunderbird".directories = [
                ".cache/thunderbird"
                ".thunderbird"
            ];
        };
    };
}
