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

    # The preview pane plays video and audio only when GStreamer has gtksink, which the default build of the good plugins leaves out
    gst-plugins-good = pkgs.gst_all_1.gst-plugins-good.override { gtkSupport = true; };

    show-preview-pane = pkgs.writeTextDir "share/nemo-python/extensions/show_preview_pane.py" (
        builtins.readFile ./show_preview_pane.py
    );

    nemo-with-preview-pane = pkgs.nemo-with-extensions.override { extensions = [ show-preview-pane ]; };

    nemo-with-extensions = nemo-with-preview-pane.overrideAttrs (old: {
        buildCommand = old.buildCommand + ''
            wrapProgram $out/bin/nemo --prefix GST_PLUGIN_SYSTEM_PATH_1_0 : ${gst-plugins-good}/lib/gstreamer-1.0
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
