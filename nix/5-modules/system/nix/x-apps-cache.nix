# X-Apps Cache #######################################################################################################################################
#
# The binary caches each X-app's CI publishes its x86_64 and aarch64 builds to, through X-App's shared nix-cache workflow, so a host fetches the apps
# instead of compiling them.
#

{ config, lib, ... }:
let
    apps = [
        "CODEX"
        "X-Backups"
        "X-Books"
        "X-Budget"
        "X-Chat"
        "X-Control"
        "X-Dev"
        "X-Fitness"
        "X-Games"
        "X-Monitor"
        "X-Movies"
        "X-Music"
        "X-Nix"
        "X-Pad"
        "X-Stream"
        "X-Tasks"
    ];
in
{
    options.technet.system.nix.xAppsCache.enable =
        lib.mkEnableOption "substituting from the X-apps' release-hosted x86_64 and aarch64 binary caches";

    config = lib.mkIf config.technet.system.nix.xAppsCache.enable {
        nix.settings = {
            # Last (50): they hold only the apps' own paths, so other builds should find theirs before asking them
            extra-substituters = map (app: "https://github.com/x-tech-laboratories/${app}/releases/download/nix-cache?priority=50") apps;
            extra-trusted-public-keys = [
                "x-apps-2:kUrwnRenKvETykNXzrH0nsKULkydJltliI8Nv7AeK7U="
                # Signs the builds published before x-apps-2; drop it once the releases have pruned them
                "x-apps-1:sM/jr7PzzcLe0V9ykoXdqWf4BqtVJq/mkWKa3osFdIY="
            ];
        };
    };
}
