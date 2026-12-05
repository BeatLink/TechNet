# GitHub Access Token ################################################################################################################################
#
# The token flake fetching authenticates with, and the nix.conf include that reads it.
#

{ config, lib, ... }:
{
    options.technet.system.nix.githubToken.enable =
        lib.mkEnableOption "the GitHub token flake fetching authenticates with";

    config = lib.mkIf config.technet.system.nix.githubToken.enable {
        # Readable by wheel, not root alone, because flakes are fetched by whichever process evaluates -- an admin's own shell as often as root -- and
        # `!include` swallows the permission error, so a user it cannot read for falls back to GitHub's anonymous rate limit without a word.
        sops.secrets.github_access_token_conf = {
            sopsFile = "${config.technet.security.sops.commonPath}/github.yaml";
            owner = "root";
            group = "wheel";
            mode = "0440";
        };

        # extraOptions is types.lines, so this joins onto whatever flakes.nix sets; mkAfter pins it last rather than trusting module order
        nix.extraOptions = lib.mkAfter ''
            !include ${config.sops.secrets.github_access_token_conf.path}
        '';
    };
}
