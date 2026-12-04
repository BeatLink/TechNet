# Locale #############################################################################################################################################
#
# The keyboard layout, language and time zone every TechNet host shares, plus the NTP client that keeps the clock honest.
#

{ config, lib, ... }:
let
    cfg = config.technet.system.locale;
in
{
    options.technet.system.locale.enable =
        lib.mkEnableOption "the shared keyboard layout, language and time zone";

    config = lib.mkIf cfg.enable (
        lib.mkMerge [
            # Keyboard Layout ------------------------------------------------------------------------------------------------------------------------
            {
                services.xserver.xkb = {
                    layout = "us";
                    variant = "";
                };
            }

            # Language -------------------------------------------------------------------------------------------------------------------------------
            {
                i18n.defaultLocale = "en_US.UTF-8";
            }

            # Time -----------------------------------------------------------------------------------------------------------------------------------
            {
                time.timeZone = "America/Jamaica";
                services.timesyncd.enable = true;
            }
        ]
    );
}
