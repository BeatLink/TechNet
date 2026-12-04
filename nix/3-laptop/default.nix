# Module Imports
#

{
    technet.security.sops.directory = "3-laptop";
    technet.codecs.enable = true;
    technet.services.activitywatch = {
        monitor = true;
        sessionTarget = "display.target"; # Cinnamon hands the user manager its display only after graphical-session.target
    };

    imports = [
        ./1-system
        ./4-apps
    ];
}
