# X-Budget Desktop ###################################################################################################################################

{
    config,
    lib,
    ...
}:
let
    cfg = config.technet.apps.core.xBudget;
in
{
    options.technet.apps.core.xBudget.enable = lib.mkEnableOption "X-Budget desktop app";

    config = lib.mkIf cfg.enable {
        # X-App's programs.x-budget installs the app set to sync on its port (27741) and opens it on TCP and UDP, with mDNS
        programs.x-budget = {
            enable = true;
            openFirewall = true;
        };

        home-manager.users.beatlink.home = {
            persistence."/Storage/Apps/Core/X-Budget".directories = [ ".config/x-budget" ];
        };
    };
}
