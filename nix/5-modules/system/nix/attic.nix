# Attic ##############################################################################################################################################
#
# Heimdall's Attic binary cache, from both sides: substituting from it, so a path built on one machine is not rebuilt on the rest, and the endpoint
# and token a host pushes into it with.
#
# The cache is public, so substituting needs no token. A host that cannot reach Heimdall -- off the network, or Heimdall down -- logs a warning per
# substitution and carries on with the remaining substituters, so it is safe on the laptop and the phone.
#
# Pushing is a separate credential. X-Nix's TechNet cache does the pushing (push_command in x-nix.nix): it pushes every closure it builds and pushes
# again any its checks find the cache still lacks paths of (retry_push), so no watcher or retry runs here.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.system.nix.attic;

    # attic looks under $XDG_CONFIG_HOME/attic; token-file keeps the credential itself out of the world-readable store.
    atticConfig = pkgs.writeTextDir "attic/config.toml" ''
        default-server = "technet"

        [servers.technet]
        endpoint = "https://attic.heimdall.technet/"
        token-file = "${config.sops.secrets.attic_push_token.path}"
    '';
in
{
    options.technet.system.nix.attic = {
        substitute.enable = lib.mkEnableOption "substituting from Heimdall's Attic cache";

        push = {
            enable = lib.mkEnableOption "the endpoint and token for pushing to Heimdall's Attic cache";

            configDir = lib.mkOption {
                type = lib.types.path;
                readOnly = true;
                description = "XDG_CONFIG_HOME for any service on this host that pushes to the cache, so they share one endpoint and token.";
            };
        };
    };

    config = lib.mkMerge [
        (lib.mkIf cfg.substitute.enable {
            nix.settings = {
                # Asked before every other cache, so a path any build here has fetched once (and pushed) never goes back to GitHub, which
                # answers parallel release downloads with 429s
                extra-substituters = [ "https://attic.heimdall.technet/technet?priority=30" ];
                extra-trusted-public-keys = [ "technet:jU6BgeS9vVCWnEsIAMqi+Zzs+O7TLBRj64jobErZdVY=" ];
            };
        })

        (lib.mkIf cfg.push.enable {
            technet.system.nix.attic.push.configDir = atticConfig;

            # Each pusher has its own token, made with `atticadm make-token --sub <host>`, so Attic records which host uploaded each path.
            sops.secrets.attic_push_token.sopsFile = "${config.technet.security.sops.path}/attic-push.yaml";
        })
    ];
}
