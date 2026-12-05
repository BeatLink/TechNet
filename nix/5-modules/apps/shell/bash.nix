# Bash ###############################################################################################################################################
#
# Bash for every shell user, with its history kept across reboots.
#

{ config, lib, ... }:
let
    cfg = config.technet.apps.shell;
    others = lib.filter (user: user != "root") cfg.users;
in
{
    options.technet.apps.shell.bash.enable =
        lib.mkEnableOption "bash with persistent history for every shell user";

    config = lib.mkIf cfg.bash.enable {
        home-manager.users = lib.genAttrs cfg.users (user: {
            programs.bash = {
                enable = true;
                historyControl = [ "ignoreboth" ];
                historyFile = "${config.users.users.${user}.home}/.local/share/bash/history";
            };

            home.persistence = lib.mkIf (user != "root") {
                "/Storage/Apps/System/Bash".directories = [ ".local/share/bash" ];
            };
        });

        environment.persistence."/persistent".directories = lib.mkIf (lib.elem "root" cfg.users) [
            {
                directory = "/root/.local/share/bash";
                user = "root";
                group = "root";
                mode = "0700";
            }
        ];
    };
}
