# Jellyfin ###########################################################################################################################################
#
# Jellyfin media server, with its state under /Storage/Services/Jellyfin, its library under /Storage, VA-API transcoding and an HTTPS vhost.
#

{ config, lib, ... }:
let
    cfg = config.technet.services.jellyfin;
in
{
    options.technet.services.jellyfin = {
        enable = lib.mkEnableOption "the Jellyfin media server";

        library = lib.mkOption {
            type = lib.types.str;
            default = "/Storage/Media";
            description = "Folder holding the media library, created for Jellyfin and the media group.";
        };

        port = lib.mkOption {
            type = lib.types.port;
            default = 8096;
            description = "Jellyfin's own HTTP port, which the vhost proxies to.";
        };
    };

    config = lib.mkIf cfg.enable (
        lib.mkMerge [

            # Server #################################################################################################################################
            {
                services.jellyfin = {
                    enable = true;
                    dataDir = "/Storage/Services/Jellyfin";
                    hardwareAcceleration = {
                        enable = true;
                        type = "vaapi";
                        device = "/dev/dri/renderD128";
                    };
                };

                users.groups.jellyfin.gid = 936;
                users.groups.media.gid = 935;
                users.users.jellyfin.uid = 936;
                users.users.jellyfin.extraGroups = [
                    "media"
                    "render"
                    "video"
                ];

                technet.filesystems.storage.dependents = [ "jellyfin" ];

                systemd.tmpfiles.settings."Jellyfin" = {
                    "/Storage/Services/Jellyfin".d = {
                        user = "jellyfin";
                        group = "jellyfin";
                        mode = "0750";
                    };
                    "${cfg.library}".d = {
                        user = "jellyfin";
                        group = "media";
                        mode = "2775";
                    };
                    "${cfg.library}/.nobackup".f = {
                        user = "root";
                        group = "root";
                        mode = "0644";
                    };
                };
            }

            # Reverse Proxy ##########################################################################################################################
            {
                technet.services.nginx.vhosts.jellyfin = {
                    inherit (cfg) port;
                    extraConfig.extraConfig = ''
                        client_max_body_size 0;
                        proxy_buffering off;
                    '';
                };
            }
        ]
    );
}
