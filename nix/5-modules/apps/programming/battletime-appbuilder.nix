# BattleTime App Builder #############################################################################################################################

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.programming.battletimeAppbuilder;
in
{
    options.technet.apps.programming.battletimeAppbuilder.enable =
        lib.mkEnableOption "BattleTime App Builder VSCodium extension";

    config = lib.mkIf cfg.enable {
        home-manager.users.beatlink.programs.vscodium.profiles.default.extensions = [
            inputs.battletime.packages.${pkgs.stdenv.hostPlatform.system}.appbuilder
        ];
    };
}
