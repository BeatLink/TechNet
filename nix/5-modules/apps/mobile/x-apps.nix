# Mobile X-* WPE-Node Apps ###########################################################################################################################
#
# X-Books, X-Budget, X-Fitness, X-Games, X-Movies, and X-Tasks WPE-Node builds for mobile devices (WebKit via WPE-Node).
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
            desc = "X-Books mobile WPE-Node app";
            pkg = inputs.x-books.packages.${sys}.wpe-node;
            persist = "/Storage/Apps/Core/X-Books";
            slug = "x-books";
        };
        xBudget = {
            desc = "X-Budget mobile WPE-Node app";
            pkg = inputs.x-budget.packages.${sys}.wpe-node;
            persist = "/Storage/Apps/Core/X-Budget";
            slug = "x-budget";
        };
        xFitness = {
            desc = "X-Fitness mobile WPE-Node app";
            pkg = inputs.x-fitness.packages.${sys}.wpe-node;
            persist = "/Storage/Apps/Core/X-Fitness";
            slug = "x-fitness";
        };
        xGames = {
            desc = "X-Games mobile WPE-Node app";
            pkg = inputs.x-games.packages.${sys}.wpe-node;
            persist = "/Storage/Apps/Core/X-Games";
            slug = "x-games";
        };
        xMovies = {
            desc = "X-Movies mobile WPE-Node app";
            pkg = inputs.x-movies.packages.${sys}.wpe-node;
            persist = "/Storage/Apps/Core/X-Movies";
            slug = "x-movies";
        };
        xTasks = {
            desc = "X-Tasks mobile WPE-Node app";
            pkg = inputs.x-tasks.packages.${sys}.wpe-node;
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
