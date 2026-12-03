{
    technet.mcp.clients.antigravity = {
        mount = "/home/beatlink/.gemini";
        configPath = "/home/beatlink/.gemini/config/mcp_config.json";
        stripType = true;
    };

    home-manager.users.beatlink =
        { pkgs, ... }:
        {
            home = {
                packages = with pkgs; [ antigravity-ide ];
                persistence."/Storage/Apps/Programming/Antigravity" = {
                    directories = [
                        ".antigravity-ide"
                        ".config/Antigravity IDE"
                        ".config/antigravity"
                        ".gemini"
                    ];
                };
            };
        };
}
