# Node.js ############################################################################################################################################

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.programming.nodejs;
in
{
    options.technet.apps.programming.nodejs.enable = lib.mkEnableOption "Node.js and npm CLI";

    config = lib.mkIf cfg.enable {
        environment.systemPackages = [ pkgs.nodejs ];

        home-manager.users.beatlink =
            { config, ... }:
            {
                home = {
                    sessionVariables = {
                        NPM_CONFIG_USERCONFIG = "${config.xdg.configHome}/npm/npmrc";
                        npm_config_cache = "${config.xdg.cacheHome}/npm";
                    };
                    persistence."/Storage/Apps/Programming/NodeJS".files = [
                        ".config/npm/npmrc" # registry auth tokens and npm CLI settings
                    ];
                };
            };
    };
}
