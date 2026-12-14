# Antigravity IDE ####################################################################################################################################

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.programming.antigravity;
in
{
    options.technet.apps.programming.antigravity.enable = lib.mkEnableOption "Antigravity IDE";

    config = lib.mkIf cfg.enable {
        technet.mcp.clients.antigravity = {
            mount = "/home/beatlink/.gemini";
            configPath = "/home/beatlink/.gemini/config/mcp_config.json";
            stripType = true;
        };

        # The extension's downloaded ~/.gemini/bin/agy needs a real loader; replace with the nixpkgs antigravity-cli patch once nixpkgs#589441 lands
        programs.nix-ld.enable = true;

        home-manager.users.beatlink.home = {
            packages = [ pkgs.antigravity-ide ];
            persistence."/Storage/Apps/Programming/Antigravity".directories = [
                ".antigravity-ide"
                ".config/Antigravity IDE"
                ".config/antigravity"
                ".gemini"
            ];
        };
    };
}
