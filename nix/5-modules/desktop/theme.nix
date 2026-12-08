# Desktop Theme ######################################################################################################################################
#
# One option choosing the look of the Hyprland session, and the palette every module reads instead of hard-coding colours.
# Also configures Qt platform theming with Halon when enabled.
#

{
    config,
    lib,
    pkgs,
    inputs,
    ...
}:
let
    cfg = config.technet.theme;

    # GTK3 consumers (waybar) reject 8-digit hex, so translucency there needs rgba() with decimal
    # channels. Every colour is therefore also published as an "r, g, b" triplet under palette.rgb.
    hexToDec = h: (builtins.fromTOML "v = 0x${h}").v;
    rgbOf =
        hex:
        lib.concatStringsSep ", " (
            map (i: toString (hexToDec (builtins.substring i 2 hex))) [
                0
                2
                4
            ]
        );

    # Halon publishes its tokens as JSON precisely so this file does not transcribe them
    token = name: lib.removePrefix "#" inputs.halon.tokens.light.${name};

    looks = {
        # Halon's light scheme — the default, and what every application wears. Cinnamon's
        # shell theme is deliberately the dark one, set in its own exported dconf; that is the
        # single dark surface in the session, the way a panel usually is.
        halon = {
            surface = token "surface-root";
            card = token "surface-default";
            border = token "border-default";
            text = token "text-body";
            accent = token "accent";
            red = token "status-danger";
            yellow = token "status-warning";
            gtk = {
                name = "Halon";
                package = inputs.halon.packages.${pkgs.stdenv.hostPlatform.system}.halon-theme;
            };
            # Halon's own icon theme, a Colloid overlay; Cinnamon's exported dconf selects the same one
            icons = {
                name = "Halon";
                package = inputs.halon.packages.${pkgs.stdenv.hostPlatform.system}.halon-icon-theme;
            };
        };

        # Mint-Y with the aqua accent. nixpkgs' mint-themes tracks Mint's releases,
        # so this is whatever Mint currently ships as Mint-Y-Dark-Aqua.
        mint = {
            surface = "1e1e1e";
            card = "2a2a2a";
            border = "444444";
            text = "ffffff";
            accent = "5ac0c0"; # Mint-Y-Aqua
            red = "ff5555";
            yellow = "e5c07b";
            gtk = {
                name = "Mint-Y-Dark-Aqua";
                package = pkgs.mint-themes;
            };
            icons = {
                name = "Mint-Y-Aqua";
                package = pkgs.mint-y-icons;
            };
        };
    };
in
{
    imports = [ inputs.halon.nixosModules.halon ];

    options.technet.theme = {
        enable = lib.mkEnableOption "Halon Qt platform theming";

        user = lib.mkOption {
            type = lib.types.str;
            default = "beatlink";
            description = "User whose Home Manager Halon Qt theme is configured.";
        };

        look = lib.mkOption {
            type = lib.types.enum (builtins.attrNames looks);
            default = "halon";
            description = "Which look the Hyprland session wears.";
        };

        palette = lib.mkOption {
            type = lib.types.attrs;
            readOnly = true;
            description = "The chosen look's colours (hex, no #) and theme packages, for modules to read.";
        };
    };

    config = lib.mkMerge [
        {
            technet.theme.palette =
                let
                    chosen = looks.${cfg.look};
                    colours = lib.filterAttrs (
                        _: v: builtins.isString v && builtins.match "[0-9a-f]{6}" v != null
                    ) chosen;
                in
                chosen // { rgb = lib.mapAttrs (_: rgbOf) colours; };
        }

        (lib.mkIf cfg.enable {
            # Selecting the platform theme is this machine's call; what Halon looks like through it is Halon's
            qt = {
                enable = true;
                platformTheme = "qt5ct";
            };

            # The qt module exports the variable to the login session only, and systemd --user gets it
            # second-hand from the session's import-environment, which a user unit starting a Qt app can
            # beat. systemd --user reads environment.d itself before it starts anything, so a unit like
            # keepassxc.service is themed whichever of the two wins.
            environment.etc."environment.d/50-qt-platform-theme.conf".text = ''
                QT_QPA_PLATFORMTHEME=${config.qt.platformTheme}
            '';

            home-manager.users.${cfg.user} = {
                imports = [ inputs.halon.homeManagerModules.halon ];
                themes.halon = {
                    qt = true;
                    qtScheme = "light";
                };
            };
        })
    ];
}
