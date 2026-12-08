# Variety ############################################################################################################################################

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.system.variety;
in
{
    options.technet.apps.system.variety.enable = lib.mkEnableOption "Variety wallpaper changer";

    config = lib.mkIf cfg.enable {
        environment.systemPackages = [ pkgs.variety ];

        technet.desktop.apps.variety = {
            description = "Variety wallpaper changer";
            command = "${pkgs.variety}/bin/variety";
            desktopFile = "${pkgs.variety}/share/applications/variety.desktop";
        };

        home-manager.users.beatlink =
            {
                config,
                lib,
                pkgs,
                ...
            }:
            let
                # Cinnamon's lock screen reuses the desktop background and exposes no key aiming it elsewhere
                setLockScreen = pkgs.writeShellScript "variety-set-lock-screen" ''
                    exit 0
                '';
                lockScreen = "${config.home.homeDirectory}/.config/variety/scripts/set_lock_screen";
            in
            {
                home = {
                    # Variety chmods this folder at startup, so the script has to be a writable copy rather than a store symlink
                    activation.varietySetLockScreen = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
                        run rm -f ${lib.escapeShellArg lockScreen}
                        run install -Dm755 ${setLockScreen} ${lib.escapeShellArg lockScreen}
                    '';
                    persistence."/Storage/Apps/System/Variety".directories = [ ".config/variety" ];
                };

                systemd.user.services.variety.Service.Nice = 10;
            };
    };
}
