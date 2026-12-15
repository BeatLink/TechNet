# Nemo ###############################################################################################################################################
#
# The shared sidebar bookmarks, written to ~/.config/gtk-3.0/bookmarks, which every GTK file manager reads.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.nemo;

    remoteStorage = map (host: "sftp://beatlink@${lib.toLower host}.technet/Storage ${host}") (
        lib.filter (host: host != config.networking.hostName) [
            "Odin"
            "Heimdall"
            "Ragnarok"
            "Thor"
        ]
    );
in
{
    options.technet.apps.nemo = {
        enable = lib.mkEnableOption "the shared file manager bookmarks";

        computer = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            description = ''
                Bookmark lines shown in the sidebar's My Computer section, in
                order, ahead of the bookmarks below. Nemo draws that section
                from the first sidebar-bookmark-breakpoint lines of the file,
                so the breakpoint is set to the length of this list.
            '';
        };

        bookmarks = lib.mkOption {
            type = lib.types.lines;
            default = "";
            description = ''
                Contents of ~/.config/gtk-3.0/bookmarks, the standard GTK
                bookmarks file every GTK file manager reads.

                types.lines merges definitions by joining them with newlines, so
                a host adds its own by simply setting this again. The shared list
                is a definition below rather than a default here, because
                defaults are replaced by a definition rather than merged with it.

                mkBefore/mkAfter pin the sequence, which otherwise follows module
                import order: shared entries first, host ones after.
            '';
        };
    };

    config = lib.mkIf cfg.enable {
        programs.fuse.userAllowOther = true;

        technet.apps.nemo.computer = lib.mkMerge [
            (lib.mkBefore [
                "file:///Storage Storage"
                "file:///Storage/Apps Apps"
                "file:///Storage/Files Files"
            ])
            (lib.mkAfter remoteStorage)
        ];

        technet.apps.nemo.bookmarks = lib.mkBefore ''
            file:///Storage/Files/00-Inbox Inbox
            file:///Storage/Files/01-Career Career
            file:///Storage/Files/02-Finances Finances
            file:///Storage/Files/03-Legal Legal
            file:///Storage/Files/04-Home Home
            file:///Storage/Files/05-Car Car
            file:///Storage/Files/06-Fitness Fitness
            file:///Storage/Files/07-Grooming Grooming
            file:///Storage/Files/08-Sexual Sexual
            file:///Storage/Files/09-Social Social
            file:///Storage/Files/10-Health Health
            file:///Storage/Files/11-Mental Mental
            file:///Storage/Files/12-Identity Identity
            file:///Storage/Files/13-Tech Tech
            file:///Storage/Files/14-Productivity Productivity
            file:///Storage/Files/15-Fun Fun
        '';

        home-manager.users.beatlink = {
            # nemo-desktop rewrites the file at every login, replacing the symlink, and the backup it earns collides on the next switch
            home.file.".config/gtk-3.0/bookmarks" = {
                text = lib.concatStringsSep "\n" (
                    cfg.computer ++ lib.filter (line: line != "") (lib.splitString "\n" cfg.bookmarks)
                );
                force = true;
            };

            systemd.user.services.nemo-sidebar-breakpoint = {
                Unit = {
                    Description = "Point Nemo's My Computer section at the computer bookmarks";
                    After = [ "dconf-load-org-nemo.service" ];
                };
                Service = {
                    Type = "oneshot";
                    RemainAfterExit = true;
                    ExecStart = "${pkgs.dconf}/bin/dconf write /org/nemo/window-state/sidebar-bookmark-breakpoint ${toString (lib.length cfg.computer)}";
                };
                Install.WantedBy = [ "default.target" ];
            };
        };
    };
}
