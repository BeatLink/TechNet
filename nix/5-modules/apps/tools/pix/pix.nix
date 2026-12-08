# Pix ################################################################################################################################################

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.tools.pix;
in
{
    options.technet.apps.tools.pix.enable =
        lib.mkEnableOption "Pix image viewer with animated WebP gdk-pixbuf support";

    config = lib.mkIf cfg.enable {
        technet.desktop.dconf.roots = [ ./dconf ];

        programs.gdk-pixbuf.modulePackages = [ pkgs.webp-pixbuf-loader ];

        nixpkgs.overlays = [
            (final: prev: {
                pix = prev.pix.overrideAttrs (old: {
                    postPatch = (old.postPatch or "") + ''
                        substituteInPlace extensions/cairo_io/main.c \
                            --replace-fail '"image/webp",' '"image/x-webp-handled-by-gdk-pixbuf",'
                        substituteInPlace pix/pixbuf-io.c \
                            --replace-fail 'g_content_type_equals (mime_type, "image/gif")' \
                                           'g_content_type_equals (mime_type, "image/gif") || g_content_type_equals (mime_type, "image/webp")'
                        substituteInPlace pix/gth-main-default-types.c \
                            --replace-fail 'g_content_type_is_a (mime_types[i], "image/gif")' \
                                           'g_content_type_is_a (mime_types[i], "image/gif") || g_content_type_is_a (mime_types[i], "image/webp")'
                    '';

                    postInstall = (old.postInstall or "") + ''
                        export GDK_PIXBUF_MODULE_FILE="${
                            final.gnome._gdkPixbufCacheBuilder_DO_NOT_USE {
                                extraLoaders = [
                                    final.libheif.lib
                                    final.libjxl
                                    final.librsvg
                                    final.webp-pixbuf-loader
                                ];
                            }
                        }"
                    '';
                });
            })
        ];

        home-manager.users.beatlink.home = {
            packages = [ pkgs.pix ];
            persistence."/Storage/Apps/Tools/Pix".directories = [ ".config/pix" ];
        };
    };
}
