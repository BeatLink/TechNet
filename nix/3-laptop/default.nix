# Module Imports
#

{
    technet.security.sops.directory = "3-laptop";
    technet.services.activitywatch = {
        monitor = true;
        sessionTarget = "display.target"; # Cinnamon hands the user manager its display only after graphical-session.target
    };

    imports = [
        ./4-apps
    ];
}
