{
    home-manager.users.beatlink =
        { pkgs, ... }:
        {
            home = {
                packages = with pkgs; [ antigravity-ide ];
                persistence."/Storage/Apps/Programming/Antigravity" = {
                    directories = [
                        ".antigravity-ide"
                        ".config/Antigravity"
                        ".gemini"
                    ];
                };
            };
        };
}
