# X-Stream Desktop ###################################################################################################################################

{
    config,
    lib,
    ...
}:
let
    cfg = config.technet.apps.core.xStream;
in
{
    options.technet.apps.core.xStream.enable = lib.mkEnableOption "X-Stream desktop app";

    config = lib.mkIf cfg.enable {
        # X-App's programs.x-stream installs the app set to sync on its port (27791) and opens it on TCP and UDP, with mDNS
        programs.x-stream = {
            enable = true;
            openFirewall = true;
        };

        home-manager.users.beatlink.home = {
            persistence."/Storage/Apps/Core/X-Stream".directories = [ ".config/x-stream" ];
        };
    };
}
