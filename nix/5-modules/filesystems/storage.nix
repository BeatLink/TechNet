# Storage Directories ################################################################################################################################
#
# Creates /Storage, and for the user who opts in, the area folders under /Storage/Files, which the XDG directories point into so saved files survive the rollback.
#

{ config, lib, ... }:
let
    cfg = config.technet.filesystems.storage;

    areas = import ../../6-lib/areas.nix;

    xdgDirs = {
        desktop = "00-Inbox";
        documents = "00-Inbox";
        download = "00-Inbox";
        music = "15-Fun/Music";
        pictures = "00-Inbox";
        videos = "00-Inbox";
    };
in
{
    options.technet.filesystems.storage = {
        enable = lib.mkEnableOption "the /Storage tree";

        files.enable = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Whether to create /Storage/Files and the area folders; off on hosts that hold no synced files.";
        };

        xdgUser = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "User who owns the XDG directories under /Storage/Files and whose Home Manager XDG directories point there.";
        };

        extraPlaces = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            description = "Additional directories under /Storage/Files owned by xdgUser and bookmarked in Nemo.";
        };
    };

    config = lib.mkIf cfg.enable (
        lib.mkMerge [
            {
                systemd.tmpfiles.settings."Storage" = {
                    # Root-owned, because systemd-tmpfiles refuses to act on any path whose ownership changes under a non-root directory: with this owned by a
                    # user, every rule below /Storage/Services silently did nothing. 1777 keeps it writable by everyone, so nothing else changes.
                    "/Storage".d = {
                        user = "root";
                        group = "root";
                        mode = "1777";
                    };
                    "/Storage/Apps".d = {
                        user = "root"; # Root-owned because impermanence creates each app's bind-mount source under it itself
                        group = "root";
                        mode = "0755";
                    };
                    "/Storage/Services".d = {
                        user = "root"; # Root-owned so per-service tmpfiles rules beneath it are not skipped
                        group = "root";
                        mode = "0755";
                    };
                };
            }

            (lib.mkIf cfg.files.enable {
                # Root-owned for the same reason as /Storage above, so the backup rules below it apply; 1777 keeps Syncthing able to make new folder roots here.
                systemd.tmpfiles.settings."Storage"."/Storage/Files".d = {
                    user = "root";
                    group = "root";
                    mode = "1777";
                };
            })

            (lib.mkIf (cfg.files.enable && cfg.xdgUser != null) {
                systemd.tmpfiles.settings."Storage" =
                    lib.genAttrs (map (dir: "/Storage/Files/${dir}") (lib.unique (areas ++ lib.attrValues xdgDirs)))
                        (_: {
                            d = {
                                user = cfg.xdgUser;
                                group = config.users.users.${cfg.xdgUser}.group;
                                mode = "0755";
                            };
                        });

                home-manager.users.${cfg.xdgUser}.xdg.userDirs = {
                    enable = true;
                }
                // lib.mapAttrs (_: dir: "/Storage/Files/${dir}") xdgDirs;
            })

            (lib.mkIf (cfg.files.enable && cfg.xdgUser != null && cfg.extraPlaces != [ ]) {
                systemd.tmpfiles.settings."Storage-Extra" = lib.listToAttrs (
                    map (place: {
                        name = "/Storage/Files/${place}";
                        value.d = {
                            user = cfg.xdgUser;
                            group = config.users.users.${cfg.xdgUser}.group;
                            mode = "0755";
                        };
                    }) cfg.extraPlaces
                );

                technet.apps.nemo.computer = map (place: "file:///Storage/Files/${place} ${place}") cfg.extraPlaces;
            })
        ]
    );
}
