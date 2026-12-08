# Git Commit Signing #################################################################################################################################

{ config, lib, ... }:
let
    cfg = config.technet.apps.tools.gitSigning;
in
{
    options.technet.apps.tools.gitSigning.enable =
        lib.mkEnableOption "automatic SSH git commit signing from sops";

    config = lib.mkIf cfg.enable {
        sops.secrets.git_signing_key = {
            sopsFile = "${config.technet.security.sops.path}/git-signing.yaml";
            owner = "beatlink";
        };

        home-manager.users.beatlink.programs.git.signing = {
            format = "ssh";
            key = config.sops.secrets.git_signing_key.path;
            signByDefault = true;
        };
    };
}
