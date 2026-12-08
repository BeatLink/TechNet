# X-Budget Desktop ###################################################################################################################################

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.core.xBudget;
in
{
    options.technet.apps.core.xBudget.enable = lib.mkEnableOption "X-Budget desktop app";

    config = lib.mkIf cfg.enable {
        home-manager.users.beatlink.home = {
            packages = [ inputs.x-budget.packages.${pkgs.stdenv.hostPlatform.system}.desktop ];
            persistence."/Storage/Apps/Core/X-Budget".directories = [ ".config/x-budget" ];
        };
    };
}
