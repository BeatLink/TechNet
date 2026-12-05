# Waypipe ############################################################################################################################################
#
# Runs Wayland applications from another host inside one shared session per host, so they share a bus, a portal stack and the displaying host's
# speakers.
#
# waypipe-desktop owns the sessions, launchers and options; this module supplies the two roles, their keys and the apps they trade. A client reaches
# each server through an alias <server>-waypipe, which its apps name as their `host`. A server lets in every host whose identity carries a
# waypipe.publicKey, for exactly the apps that host points at it.
#
# The roles are separate options rather than one enable, because they need different things: a host that only displays needs a client key and an ssh
# alias, and a host that only runs the applications needs an sshd and the other side's public key.
#

{
    config,
    lib,
    inputs,
    pkgs,
    technetHosts,
    ...
}:
let
    cfg = config.technet.services.waypipe;
    hostName = lib.toLower config.networking.hostName;
    suffix = "-waypipe";

    servers = lib.unique (
        lib.filter (host: lib.hasSuffix suffix host) (lib.mapAttrsToList (_: app: app.host or "") cfg.apps)
    );

    # Each client's apps that run here, read from its own configuration so nothing is written out twice
    clients = lib.filterAttrs (_: client: client.apps != [ ]) (
        lib.mapAttrs
            (name: host: {
                inherit (host.waypipe) publicKey;
                apps = lib.filter (app: (app.host or null) == "${hostName}${suffix}") (
                    lib.attrValues inputs.self.nixosConfigurations.${name}.config.technet.services.waypipe.apps
                );
            })
            (
                lib.filterAttrs (
                    name: host: host.waypipe.publicKey != null && inputs.self.nixosConfigurations ? ${name}
                ) technetHosts
            )
    );
in
{
    imports = [ inputs.waypipe-desktop.nixosModules.default ];

    options.technet.services.waypipe = {
        client.enable = lib.mkEnableOption "waypipe launchers for applications run on other hosts"; # Needs a waypipe.yaml under the host's secrets directory

        server.enable = lib.mkEnableOption "running this host's applications on the screens of hosts that point their apps here";

        user = lib.mkOption {
            type = lib.types.str;
            default = "beatlink";
            description = "Account that launches the applications on the client and runs them on the server.";
        };

        # Forwarded verbatim, so waypipe-desktop's own module stays the one place these are described
        apps = lib.mkOption {
            type = lib.types.attrsOf lib.types.anything;
            default = { };
            description = "Applications run on another host and displayed on this one, as programs.waypipe-desktop.apps definitions.";
        };
    };

    config = lib.mkMerge [
        # Package ------------------------------------------------------------------------------------------------------------------------------------
        (lib.mkIf (cfg.client.enable || cfg.server.enable) {
            nixpkgs.overlays = [
                inputs.waypipe-desktop.overlays.default # Rebuilds the wrapper against this system's waypipe, which its own flake output would miss
            ];
        })

        # Launchers ----------------------------------------------------------------------------------------------------------------------------------
        (lib.mkIf cfg.client.enable {
            home-manager.users.${cfg.user} = {
                imports = [ inputs.waypipe-desktop.homeModules.default ];

                programs.waypipe-desktop = {
                    enable = true;
                    inherit (cfg) apps;
                    package = pkgs.waypipe-desktop; # The overlay build, so the wrapper picks up the patched waypipe off this host's package set

                    # Declared rather than left to the tool's runtime hostname, so the sockets keep their names if this host ever gains a domain
                    sessionName = hostName;
                };
            };
        })

        # Reaching the far side ----------------------------------------------------------------------------------------------------------------------
        (lib.mkIf cfg.client.enable {
            sops.secrets.waypipe_key = {
                sopsFile = "${config.technet.security.sops.path}/waypipe.yaml";
                owner = cfg.user;
            };

            # A dedicated alias per server, so the waypipe key never displaces the agent key on a plain `ssh <server>`. <server>.technet already
            # answers with the LAN or the tunnel address to suit the network, so there is no second path worth probing for.
            programs.ssh.extraConfig = lib.concatMapStrings (alias: ''

                Host ${alias}
                    HostName ${lib.removeSuffix suffix alias}.technet
                    User ${cfg.user}
                    IdentityFile ${config.sops.secrets.waypipe_key.path}
                    IdentitiesOnly yes
            '') servers;
        })

        # Letting the near side in -------------------------------------------------------------------------------------------------------------------
        (lib.mkIf cfg.server.enable {
            services.waypipe-desktop = {
                enable = true;
                inherit (cfg) user;
                authorizedKeys = lib.mapAttrsToList (_: client: client.publicKey) clients;
                sessions = map lib.toLower (lib.attrNames clients);
                apps = lib.concatMap (
                    client:
                    map (app: {
                        inherit (app) command;
                        environment = lib.attrNames (app.environment or { });
                    }) client.apps
                ) (lib.attrValues clients);
            };
        })
    ];
}
