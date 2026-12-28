# Desktop Tools ######################################################################################################################################
#
# Individual desktop utility applications with their Home Manager packages and persistence paths.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.tools;

    simpleApps = {
        calculator = {
            desc = "GNOME Calculator";
            pkg = pkgs.gnome-calculator;
            persistPath = "/Storage/Apps/Tools/Calculator";
            dirs = [ ];
        };
        cheese = {
            desc = "Cheese webcam booth";
            pkg = pkgs.cheese;
            persistPath = "/Storage/Apps/Tools/Cheese";
            dirs = [ ];
        };
        czkawka = {
            desc = "Czkawka duplicate finder";
            pkg = pkgs.czkawka;
            persistPath = "/Storage/Apps/Tools/Czkawka";
            dirs = [
                ".cache/czkawka"
                ".config/czkawka"
            ];
        };
        drawio = {
            desc = "draw.io diagram editor";
            pkg = pkgs.drawio;
            persistPath = "/Storage/Apps/Tools/Drawio";
            dirs = [ ".config/draw.io" ];
        };
        inkscape = {
            desc = "Inkscape vector graphics editor";
            pkg = pkgs.inkscape;
            persistPath = "/Storage/Apps/Tools/Inkscape";
            dirs = [
                ".cache/inkscape"
                ".config/inkscape"
            ];
        };
        libreoffice = {
            desc = "LibreOffice office suite";
            pkg = pkgs.libreoffice;
            persistPath = "/Storage/Apps/Tools/LibreOffice";
            dirs = [ ".config/libreoffice" ];
        };
        packetTracer = {
            desc = "Cisco Packet Tracer 9";
            # Every Odin build fails unless this version's installer is in Heimdall's store, so add it there before raising this (docs/odin.md)
            pkg = pkgs.cisco-packet-tracer_9.override { version = "9.2.0"; };
            persistPath = "/Storage/Apps/Tools/PacketTracer";
            dirs = [ "pt" ];
        };
        universalAndroidDebloater = {
            desc = "Universal Android Debloater";
            pkg = pkgs.universal-android-debloater;
            persistPath = "/Storage/Apps/Tools/Universal-Android-Debloater";
            dirs = null;
        };
        videoDownloader = {
            desc = "Video Downloader GUI";
            pkg = pkgs.video-downloader;
            persistPath = "/Storage/Apps/Tools/Video-Downloader";
            dirs = [ ".cache/youtube-dlp" ];
        };
        wmctrl = {
            desc = "wmctrl X11 window control utility";
            pkg = pkgs.wmctrl;
            persistPath = null;
            dirs = null;
        };
        xed = {
            desc = "Xed text editor";
            pkg = pkgs.xed-editor;
            persistPath = "/Storage/Apps/Tools/Xed";
            dirs = [ ".config/xed" ];
        };
        xreader = {
            desc = "XReader document viewer";
            pkg = pkgs.xreader;
            persistPath = "/Storage/Apps/Tools/XReader";
            dirs = [ ".config/xreader" ];
        };
        xviewer = {
            desc = "XViewer image viewer";
            pkg = pkgs.xviewer;
            persistPath = "/Storage/Apps/Tools/XViewer";
            dirs = [ ".config/xviewer" ];
        };
    };

    enabledApps = lib.filterAttrs (name: _: cfg.${name}.enable) simpleApps;
in
{
    options.technet.apps.tools = lib.mapAttrs (_: app: {
        enable = lib.mkEnableOption app.desc;
    }) simpleApps;

    config = lib.mkIf (enabledApps != { }) {
        # TEMPORARY: drawio's npm-lockfile-fix declares the wrong version; remove once nixos-unstable has NixOS/nixpkgs#607248.
        nixpkgs.overlays = [
            (_: prev: {
                npm-lockfile-fix = prev.npm-lockfile-fix.overridePythonAttrs {
                    postPatch = ''
                        substituteInPlace setup.py --replace-fail 'version="0.1.0"' 'version="0.1.1"'
                    '';
                };
            })
        ];

        home-manager.users.beatlink.home = {
            packages = lib.mapAttrsToList (_: app: app.pkg) enabledApps;
            persistence = lib.listToAttrs (
                lib.concatLists (
                    lib.mapAttrsToList (
                        _: app:
                        lib.optional (app.persistPath != null) (
                            lib.nameValuePair app.persistPath (lib.optionalAttrs (app.dirs != null) { directories = app.dirs; })
                        )
                    ) enabledApps
                )
            );
        };
    };
}
