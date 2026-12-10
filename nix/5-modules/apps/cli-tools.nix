# Command Line Tools #################################################################################################################################
#
# The tools every host carries for editing, browsing files and disks, inspecting the system and downloading.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.cliTools;
in
{
    options.technet.apps.cliTools.enable =
        lib.mkEnableOption "the command line tools every host carries";

    config = lib.mkIf cfg.enable {
        environment.systemPackages = with pkgs; [
            nano
            ncdu
            tree
            htop
            iputils
            pciutils
            smartmontools
            usbutils
            curl
            wget
        ]
        # fastfetch is always built with every desktop integration (EFL, GTK, GStreamer), too much to cross-compile for the Glass
        ++ lib.optional (!pkgs.stdenv.hostPlatform.isArmv7) fastfetch;

        home-manager.users = lib.genAttrs config.technet.apps.shell.users (
            _:
            { config, ... }:
            {
                xdg.configFile."wgetrc".text = "hsts-file = ${config.xdg.cacheHome}/wget-hsts\n";
                home.sessionVariables.WGETRC = "${config.xdg.configHome}/wgetrc";
            }
        );
    };
}
