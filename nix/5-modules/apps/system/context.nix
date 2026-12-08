# Context ############################################################################################################################################

{ config, lib, ... }:
let
    cfg = config.technet.apps.system.context;
in
{
    options.technet.apps.system.context.enable =
        lib.mkEnableOption "Context desktop shell state persistence";

    config = lib.mkIf cfg.enable {
        home-manager.users.beatlink.home.persistence."/Storage/Apps/System/Context".directories = [
            ".local/share/context"
        ];
    };
}
