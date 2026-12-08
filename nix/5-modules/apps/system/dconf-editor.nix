# Dconf Editor #######################################################################################################################################

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.system.dconfEditor;
in
{
    options.technet.apps.system.dconfEditor.enable = lib.mkEnableOption "dconf-editor GUI";

    config = lib.mkIf cfg.enable {
        environment.systemPackages = [ pkgs.dconf-editor ];
    };
}
