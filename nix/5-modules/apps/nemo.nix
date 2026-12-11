# Nemo ###############################################################################################################################################
#
# The shared sidebar bookmarks, written to ~/.config/gtk-3.0/bookmarks, which every GTK file manager reads.
#

{
    config,
    lib,
    ...
}:
let
    cfg = config.technet.apps.nemo;

    remoteStorage =
        lib.concatMapStringsSep "\n" (host: "sftp://beatlink@${lib.toLower host}.technet/Storage ${host}")
            (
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

        technet.apps.nemo.bookmarks = lib.mkBefore ''
            file:///Storage/Files/Documents Documents
            file:///Storage/Files/Downloads Downloads
            file:///Storage/Files/eBooks eBooks
            file:///Storage/Files/Games Games
            file:///Storage/Files/Music Music
            file:///Storage/Files/Pictures Pictures
            file:///Storage/Files/Sounds Sounds
            file:///Storage/Files/0-Inbox Inbox
            file:///Storage/Files/1-Career Career
            file:///Storage/Files/2-Finances Finances
            file:///Storage/Files/3-Legal Legal
            file:///Storage/Files/4-Home Home
            file:///Storage/Files/5-Car Car
            file:///Storage/Files/6-Fitness Fitness
            file:///Storage/Files/7-Grooming Grooming
            file:///Storage/Files/8-Sexual Sexual
            file:///Storage/Files/9-Social Social
            file:///Storage/Files/10-Health Health
            file:///Storage/Files/11-Mental Mental
            file:///Storage/Files/12-Identity Identity
            file:///Storage/Files/13-Tech Tech
            file:///Storage/Files/14-Productivity Productivity
            file:///Storage/Files/15-Fun Fun
            file:///Storage Storage
            ${remoteStorage}
        '';

        home-manager.users.beatlink = {
            # nemo-desktop rewrites the file at every login, replacing the symlink, and the backup it earns collides on the next switch
            home.file.".config/gtk-3.0/bookmarks" = {
                text = lib.concatStringsSep "\n" (
                    lib.filter (line: line != "") (lib.splitString "\n" cfg.bookmarks)
                );
                force = true;
            };
        };
    };
}
