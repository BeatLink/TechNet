# GitHub CLI #########################################################################################################################################

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.programming.gh;
in
{
    options.technet.apps.programming.gh.enable = lib.mkEnableOption "GitHub CLI (gh)";

    config = lib.mkIf cfg.enable {
        environment.systemPackages = [ pkgs.gh ];
        home-manager.users.beatlink.home.persistence."/Storage/Apps/Programming/GitHubCLI".directories = [
            ".config/gh" # OAuth token, host and CLI settings
        ];
    };
}
