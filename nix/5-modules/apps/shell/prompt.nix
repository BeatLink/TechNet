# Prompt #############################################################################################################################################
#
# A powerline prompt for every shell user, showing who and where they are, the repository state and the last exit code.
#

{ config, lib, ... }:
let
    cfg = config.technet.apps.shell;
in
{
    options.technet.apps.shell.prompt.enable =
        lib.mkEnableOption "the powerline-go prompt for every shell user";

    config = lib.mkIf cfg.prompt.enable {
        home-manager.users = lib.genAttrs cfg.users (_: {
            programs.powerline-go = {
                enable = true;
                modules = [
                    "user"
                    "host"
                    "cwd"
                    "perms"
                    "ssh"
                    "git"
                    "venv"
                    "nix-shell"
                    "exit"
                    "jobs"
                    "root"
                ];
            };
        });
    };
}
