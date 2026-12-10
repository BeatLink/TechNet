# Cinnamon Desktop Environment #######################################################################################################################
#
# Cinnamon desktop environment with LightDM web-greeter, Halon theme, custom extensions/applets, and dconf exports.
#

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.desktop.cinnamon;

    webGreeter = inputs.web-greeter.packages.${pkgs.stdenv.hostPlatform.system}.web-greeter;
    halonGreeterTheme = inputs.halon.packages.${pkgs.stdenv.hostPlatform.system}.halon-lightdm-theme;

    # QtWebEngine's GPU compositor cannot make a Skia representation of its Ozone backing on this iGPU, so every
    # layer above the page background fails to paint and the greeter shows an empty screen; software compositing draws it.
    webGreeterWrapped = pkgs.writeShellScriptBin "web-greeter" ''
        export QTWEBENGINE_CHROMIUM_FLAGS="--disable-gpu-compositing ''${QTWEBENGINE_CHROMIUM_FLAGS:-}"
        exec ${webGreeter}/bin/web-greeter "$@"
    '';

    # LightDM starts the greeter from this desktop entry's Exec, so the wrapper only takes effect once the entry names it
    webGreeterXgreeters = pkgs.runCommand "web-greeter-xgreeters" { } ''
        mkdir -p "$out"
        substitute ${webGreeter.xgreeters}/web-greeter.desktop "$out/web-greeter.desktop" \
            --replace-fail "${webGreeter}/bin/web-greeter" "${webGreeterWrapped}/bin/web-greeter"
    '';

    alwaysOnTopExtension =
        let
            uuid = "always-on-top@technet";
        in
        pkgs.runCommand "cinnamon-extension-${uuid}" { } ''
            install -Dm444 ${./always-on-top/extension.js} "$out/share/cinnamon/extensions/${uuid}/extension.js"
            install -Dm444 ${./always-on-top/metadata.json} "$out/share/cinnamon/extensions/${uuid}/metadata.json"
        '';

    tangApplet =
        let
            uuid = "tang@technet";
        in
        pkgs.runCommand "cinnamon-applet-${uuid}" { } ''
            install -Dm444 ${./tang/applet.js} "$out/share/cinnamon/applets/${uuid}/applet.js"
            install -Dm444 ${./tang/metadata.json} "$out/share/cinnamon/applets/${uuid}/metadata.json"
        '';

    trayDrawerApplet =
        let
            uuid = "tray-drawer@beatlink";
        in
        pkgs.runCommand "cinnamon-applet-${uuid}" { } ''
            mkdir -p "$out/share/cinnamon/applets"
            cp -r ${inputs.tray-drawer}/${uuid}/files/${uuid} "$out/share/cinnamon/applets/${uuid}"
        '';
in
{
    options.technet.desktop.cinnamon = {
        enable = lib.mkEnableOption "Cinnamon desktop environment with LightDM web-greeter and custom spices";

        user = lib.mkOption {
            type = lib.types.str;
            default = "beatlink";
            description = "User whose Home Manager Cinnamon session and persistence are configured.";
        };
    };

    config = lib.mkIf cfg.enable (
        lib.mkMerge [

            # Display & Session ######################################################################################################################
            {
                technet.desktop = {
                    displayWait.enable = true;
                    dconf.roots = [ ./dconf ];
                };

                environment = {
                    sessionVariables = {
                        NIXOS_OZONE_WL = "1"; # Read by the nixpkgs Chromium and Electron wrappers, which add their Wayland flags only when WAYLAND_DISPLAY is set too
                        QT_QPA_PLATFORM = "wayland;xcb"; # Qt takes the entries in turn, so Qt 5 stops defaulting to xcb while keeping it as the fallback
                    };

                    # web-greeter reads this path unconditionally; it has no XDG or per-user lookup
                    etc."lightdm/web-greeter.toml".text = ''
                        layouts = [ "us" ]

                        [greeter]
                        debug-mode = false
                        detect-theme-errors = true
                        screensaver-timeout = 300
                        secure-mode = true
                        theme = "${halonGreeterTheme.themePath}" # An absolute path, since the theme lives outside web-greeter's own themes directory
                        icon-theme = "Bibata-Modern-Classic" # Named icon-theme, but the greeter only feeds it to XCURSOR_THEME

                        [features.battery]
                        enabled = true

                        # Off because the greeter writes /sys/class/backlight directly, which the lightdm user cannot do
                        [features.backlight]
                        enabled = false
                        value = 10
                        steps = 0

                        [branding]
                        background-images-dir = "/run/current-system/sw/share/backgrounds"
                        logo-image = "${webGreeter}/share/icons/hicolor/scalable/apps/com.github.jezerm.web-greeter.svg"
                        user-image = "${webGreeter}/share/icons/hicolor/scalable/apps/com.github.jezerm.web-greeter.svg"
                    '';

                    systemPackages =
                        with pkgs;
                        [
                            gnome-themes-extra
                            libnotify
                            ddcutil
                            i2c-tools
                            brightnessctl
                            bibata-cursors # The greeter resolves its cursor through XCURSOR_PATH, which covers the system profile
                            alwaysOnTopExtension
                            trayDrawerApplet
                            inputs.battery-guardian.packages.${pkgs.stdenv.hostPlatform.system}.default
                        ]
                        ++ lib.optional config.technet.security.tang.server.enable tangApplet;

                    cinnamon.excludePackages = with pkgs; [
                        onboard
                        gnome-calendar
                        gnome-terminal
                        warpinator
                        celluloid
                    ];
                };

                services = {
                    displayManager = {
                        logToFile = false;
                        logToJournal = false;
                        # X11, because no ScreenCast portal exists for Cinnamon Wayland and screen sharing needs one
                        defaultSession = "cinnamon"; # Muffin asks for an oversized framebuffer if this session loses its last output, which only an X restart clears
                    };
                    xserver = {
                        enable = true; # Enables X11 Server
                        displayManager.lightdm = {
                            enable = true; # Enables LightDM Login Manager
                            # Puts the graphical session on VT7 instead of VT1. NixOS defaults
                            # minimum-vt to 1, which lands X on the same VT as the first getty
                            # and makes Ctrl+Alt+F1..F6 unusable. This key is emitted after the
                            # module's own, so it wins.
                            extraConfig = ''
                                minimum-vt = 7
                                user-authority-in-system-dir = true
                            '';
                            # The seat default is only web-greeter's last fallback, behind the user's own AccountsService session, so it needs the stamp below.
                            extraSeatDefaults = ''
                                user-session = cinnamon
                            '';
                            greeters.gtk.enable = false; # Defaults on, and its own greeter definition would collide with the one below
                            # web-greeter has no NixOS module, so the greeter is named directly
                            greeter = {
                                package = webGreeterXgreeters;
                                name = "web-greeter";
                            };
                        };
                        desktopManager.cinnamon.enable = true; # Enables Cinnamon
                        enableCtrlAltBackspace = true; # Enables CTRL+ALT+Backspace for restarting X11
                        excludePackages = with pkgs; [ xterm ];
                    };
                    libinput = {
                        enable = true; # Enables Touchpad Functionality
                        # This writes AccelProfile into xorg.conf.d, which beats the matching dconf keys, so the pointer is set here rather than there.
                        mouse = {
                            accelProfile = "flat";
                            accelSpeed = "0.417607";
                        };
                    };
                };

                themes.halon.enable = true; # Installs the GTK and Cinnamon theme; the exported dconf is what selects it

                home-manager.users.${cfg.user} = {
                    xsession = {
                        scriptPath = ".local/share/X11/xsession";
                        initExtra = "ERRFILE=$HOME/.local/share/X11/xsession-errors";
                    };
                    home = {
                        packages = with pkgs; [
                            gnumake
                            gcc
                        ];
                        persistence."/Storage/Apps/System/Cinnamon" = {
                            directories = [
                                ".config/cinnamon"
                                ".config/cinnamon-session"
                                ".local/share/cinnamon"
                            ];
                            files = [
                                ".config/X-Cinnamon-xdg-terminals.list"
                                ".config/xdg-terminals.list"
                                ".config/mimeapps.list"
                            ];
                        };
                    };
                    systemd.user.services."cinnamon-spice-updater" = {
                        Unit = {
                            Description = "Cinnamon Spice Updater";
                            After = "home-${cfg.user}-.local-share-cinnamon.mount";
                        };
                        Service = {
                            ExecStart = "${pkgs.cinnamon-common}/bin/cinnamon-spice-updater --update-all";
                        };
                        Install = {
                            WantedBy = [ "default.target" ];
                        };
                    };
                };
            }

            # System Xlet Settings + Tray Drawer Cleanup + Hot Corner Barriers #######################################################################
            {
                nixpkgs.overlays = [
                    (_: prev: {
                        cinnamon = prev.cinnamon.overrideAttrs (old: {
                            # Xorg refuses a client's 33rd pointer barrier, which aborts Cinnamon, and hot corners leaked theirs on every monitor change
                            patches = old.patches ++ [ ./patches/cinnamon-hot-corner-destroy-barriers.patch ];
                            preFixup = old.preFixup + ''
                                gappsWrapperArgs+=(--prefix PYTHONPATH : "$program_PYTHONPATH")
                            '';
                            # Remove stock tray applets replaced by tray-drawer, and teach xlet-settings.py to find system-profile spices.
                            postInstall = (old.postInstall or "") + ''
                                rm -r "$out/share/cinnamon/applets/systray@cinnamon.org" "$out/share/cinnamon/applets/xapp-status@cinnamon.org"
                                sed -i '/self.xlet_dir = f"{home}\/.local\/share\/cinnamon\/{self.type}s\/{self.uuid}"/a\        if not os.path.exists(self.xlet_dir):\n            self.xlet_dir = f"/run/current-system/sw/share/cinnamon/{self.type}s/{self.uuid}"' \
                                    "$out/share/cinnamon/cinnamon-settings/xlet-settings.py"
                                grep -q "/run/current-system/sw/share/cinnamon/{self.type}s" "$out/share/cinnamon/cinnamon-settings/xlet-settings.py"
                            '';
                        });
                    })
                ];
            }
        ]
    );
}
