# GitHub Access Token ################################################################################################################################
#
# Mints the token flake fetching authenticates with from the permissionless TechNet-Nix GitHub App, renewed every 30 minutes since each lasts an hour.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.system.nix.githubToken;

    dir = "/run/nix-github-token";
    conf = "${dir}/access-tokens.conf";
in
{
    options.technet.system.nix.githubToken = {
        enable = lib.mkEnableOption "the GitHub token flake fetching authenticates with";

        appId = lib.mkOption {
            type = lib.types.ints.positive;
            default = 6363722;
            description = "ID of the GitHub App the token is minted from.";
        };

        installationId = lib.mkOption {
            type = lib.types.ints.positive;
            default = 196584713;
            description = "ID of the App's installation the token is minted for.";
        };
    };

    config = lib.mkIf cfg.enable {
        sops.secrets.github_app_private_key.sopsFile = "${config.technet.security.sops.commonPath}/github.yaml";

        # Group wheel, not root alone: admins' own shells fetch flakes too, and an unreadable `!include` silently drops them to anonymous.
        systemd.tmpfiles.settings."nix-github-token".${dir}.d = {
            user = "root";
            group = "wheel";
            mode = "0750";
        };

        nix.extraOptions = lib.mkAfter ''
            !include ${conf}
        '';

        # Mint ---------------------------------------------------------------------------------------------------------------------------------------
        # Signs a JWT as the App, trades it for an installation token, and swaps it in for the last one.
        systemd.services.nix-github-token = {
            description = "Mint the GitHub token Nix fetches flakes with";
            after = [ "network-online.target" ];
            wants = [ "network-online.target" ];
            path = with pkgs; [
                coreutils
                curl
                findutils
                jq
                openssl
            ];
            serviceConfig = {
                Type = "oneshot";
                LoadCredential = "key:${config.sops.secrets.github_app_private_key.path}";
            };
            script = ''
                # A token GitHub no longer accepts fails every fetch outright, where no token at all only drops to the anonymous rate limit.
                trap 'find ${dir} -name access-tokens.conf -mmin +55 -delete' EXIT

                b64() { openssl base64 -A | tr '+/' '-_' | tr -d '='; }
                now=$(date +%s)
                header=$(printf '{"alg":"RS256","typ":"JWT"}' | b64)
                payload=$(printf '{"iat":%d,"exp":%d,"iss":"%d"}' $((now - 60)) $((now + 540)) ${toString cfg.appId} | b64)
                signature=$(printf '%s.%s' "$header" "$payload" | openssl dgst -sha256 -binary -sign "$CREDENTIALS_DIRECTORY/key" | b64)

                token=$(curl -fsS --retry 6 --retry-all-errors --retry-max-time 90 -X POST \
                    -H "Authorization: Bearer $header.$payload.$signature" \
                    -H "Accept: application/vnd.github+json" \
                    https://api.github.com/app/installations/${toString cfg.installationId}/access_tokens | jq -er .token)

                tmp=$(mktemp ${dir}/.conf.XXXXXX)
                printf 'access-tokens = github.com=%s\n' "$token" > "$tmp"
                chgrp wheel "$tmp"
                chmod 0440 "$tmp"
                mv -f "$tmp" ${conf}
            '';
        };

        systemd.timers.nix-github-token = {
            description = "Renew the GitHub token Nix fetches flakes with";
            wantedBy = [ "timers.target" ];
            timerConfig = {
                OnBootSec = "30s";
                OnUnitActiveSec = "30min";
            };
        };
    };
}
