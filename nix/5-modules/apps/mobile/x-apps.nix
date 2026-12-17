# Mobile X-* WebView Apps ############################################################################################################################
#
# X-Books, X-Budget, X-Fitness, X-Games, X-Media-Tracker, and X-Tasks webview builds for mobile devices (WebKit via X-WebView).
#

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.mobile;
    sys = pkgs.stdenv.hostPlatform.system;

    apps = {
        xBooks = {
            desc = "X-Books mobile webview app";
            pkg = inputs.x-books.packages.${sys}.webview;
            persist = "/Storage/Apps/Core/X-Books";
            slug = "x-books";
        };
        xBudget = {
            desc = "X-Budget mobile webview app";
            pkg = inputs.x-budget.packages.${sys}.webview;
            persist = "/Storage/Apps/Core/X-Budget";
            slug = "x-budget";
        };
        xFitness = {
            desc = "X-Fitness mobile webview app";
            pkg = inputs.x-fitness.packages.${sys}.webview;
            persist = "/Storage/Apps/Core/X-Fitness";
            slug = "x-fitness";
        };
        xGames = {
            desc = "X-Games mobile webview app";
            pkg = inputs.x-games.packages.${sys}.webview;
            persist = "/Storage/Apps/Core/X-Games";
            slug = "x-games";
        };
        xMediaTracker = {
            desc = "X-Media-Tracker mobile webview app";
            pkg = inputs.x-media-tracker.packages.${sys}.webview;
            persist = "/Storage/Apps/Core/X-Media-Tracker";
            slug = "x-media-tracker";
        };
        xTasks = {
            desc = "X-Tasks mobile webview app";
            pkg = inputs.x-tasks.packages.${sys}.webview;
            persist = "/Storage/Apps/Core/X-Tasks";
            slug = "x-tasks";
        };
    };

    enabled = lib.filterAttrs (name: _: cfg.${name}.enable) apps;
in
{
    options.technet.apps.mobile = lib.mapAttrs (_: app: {
        enable = lib.mkEnableOption app.desc;
    }) apps;

    config = lib.mkIf (enabled != { }) {
        environment.systemPackages = lib.mapAttrsToList (_: app: app.pkg) enabled;

        home-manager.users.beatlink.home.persistence = lib.mapAttrs' (
            _: app:
            lib.nameValuePair app.persist {
                directories = [
                    ".config/${app.slug}"
                    ".local/share/${app.slug}"
                ];
            }
        ) enabled;
    };
}
