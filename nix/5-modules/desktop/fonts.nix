# Fonts ##############################################################################################################################################
#
# The font set every host ships.
#

{
    config,
    lib,
    pkgs,
    ...
}:
{
    options.technet.desktop.fonts.enable = lib.mkEnableOption "the shared font set";

    config = lib.mkIf config.technet.desktop.fonts.enable {
        fonts.packages = with pkgs; [
            corefonts # Microsoft fonts
            noto-fonts
            nerd-fonts.noto
        ];
    };
}
