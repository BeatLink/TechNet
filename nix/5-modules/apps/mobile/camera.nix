# Mobile Camera ######################################################################################################################################

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.mobile.camera;
in
{
    options.technet.apps.mobile.camera.enable = lib.mkEnableOption "Megapixels mobile camera app";

    config = lib.mkIf cfg.enable {
        environment.systemPackages = [ pkgs.megapixels ];
    };
}
