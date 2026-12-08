# BattleTime Companion ###############################################################################################################################

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.technet.battletimeCompanion;
in
{
    options.technet.apps.technet.battletimeCompanion.enable =
        lib.mkEnableOption "BattleTime Companion desktop app for PineTime";

    config = lib.mkIf cfg.enable {
        home-manager.users.beatlink.home = {
            packages = [ inputs.battletime.packages.${pkgs.stdenv.hostPlatform.system}.companion ];
            persistence."/Storage/Apps/TechNet/BattleTimeCompanion".directories = [
                ".config/BattleTime Companion"
                ".config/battletime-companion"
            ];
        };
    };
}
