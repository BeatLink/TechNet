# Nemo Desktop #######################################################################################################################################

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.system.nemo;

    # nemo-preview embeds a Clutter stage through clutter-gtk, which only knows GdkX11 and segfaults on a Wayland GdkWindow
    nemo-preview = pkgs.nemo-preview.overrideAttrs (_: {
        preFixup = ''
            gappsWrapperArgs+=(--set GDK_BACKEND x11)
        '';
    });
in
{
    options.technet.apps.system.nemo = {
        enable = lib.mkEnableOption "full Cinnamon Nemo file manager with thumbnailers and dconf";
        trilium.enable = lib.mkEnableOption "nemo-trilium extension for sending files to Trilium inbox";
    };

    config = lib.mkIf cfg.enable (
        lib.mkMerge [
            {
                technet.desktop.dconf.roots = [ ./dconf ];

                home-manager.users.beatlink.home = {
                    packages = with pkgs; [
                        nemo-with-extensions
                        nemo-preview
                        ffmpeg-full
                        imagemagick
                        gettext
                    ];
                    persistence."/Storage/Apps/System/Nemo".directories = [
                        ".config/nemo"
                        ".local/share/nemo"
                    ];
                };
            }

            (lib.mkIf cfg.trilium.enable {
                sops.secrets.trilium_etapi_token = {
                    sopsFile = "${config.technet.security.sops.path}/trilium.yaml";
                    owner = "beatlink";
                };

                home-manager.users.beatlink = {
                    imports = [ inputs.nemo-trilium.homeManagerModules.default ];

                    programs.nemo-trilium = {
                        enable = true;
                        settings = {
                            url = "https://trilium.heimdall.technet";
                            token_command = "cat ${config.sops.secrets.trilium_etapi_token.path}";
                            inbox = "uy1KP4Sgqy8P";
                        };
                    };
                };
            })
        ]
    );
}
