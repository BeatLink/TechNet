# X-Nix Agent ########################################################################################################################################
#
# The agent X-Nix on Heimdall reads, switches, collects and reboots this host through. It dials out to Heimdall over one WebSocket and signs in with its
# own ed25519 key, whose private half lives only in this host's x-nix-agent.yaml. It switches this host from the Attic cache with the closure X-Nix
# evaluated and built, and the module carries the sudo rules for that. On Heimdall it dials X-Nix on the same machine, so X-Nix itself runs nothing
# as root, and it runs Heimdall's jobs: flake updates, every build of the TechNet cache, and installs.
#
{
    config,
    inputs,
    lib,
    ...
}:
let
    cfg = config.technet.services.xNix.agent;
in
{
    imports = [ inputs.x-nix.nixosModules.agent ];

    options.technet.services.xNix.agent = {
        enable = lib.mkEnableOption "the X-Nix agent, which reads, switches, collects and reboots this host for X-Nix";

        url = lib.mkOption {
            type = lib.types.str;
            default = "wss://nix.heimdall.technet/api/agent";
            description = "WebSocket URL of the X-Nix server's agent endpoint.";
        };
    };

    config = lib.mkIf cfg.enable {
        users.users."x-nix-agent".uid = 971;
        users.groups."x-nix-agent".gid = 962;
        sops.secrets.x_nix_agent_key = {
            sopsFile = "${config.technet.security.sops.path}/x-nix-agent.yaml";
            owner = "x-nix-agent";
        };

        services.x-nix-agent = {
            enable = true;
            inherit (cfg) url;
            keyFile = config.sops.secrets.x_nix_agent_key.path;
            # The checks and commands a switch runs here, which the X-Nix server names but never sends as text; hosts add their own.
            switchCommands.healthCommands.sshd = "systemctl is-active --quiet sshd.service";
            # The agent refuses a server that does not sign with this key, Heimdall's x-nix-server-key.yaml; a rotation lists the new line beside this one first.
            serverPublicKeys = [
                "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJt/w3UoBWUZ16g4i7miu7FYY2aiujPJhBd98TGwNlBX x-nix-server"
            ];
        };
    };
}
