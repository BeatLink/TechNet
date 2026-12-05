# Atuin ##############################################################################################################################################
#
# End-to-end encrypted shell history shared by every host. Clients sync with whichever host enables the server, at atuin.<host>.technet.
# The account is registered once by hand, the same one-time manual step as Attic's cache; see docs/heimdall.md.
#

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.shell.atuin;
    users = config.technet.apps.shell.users;

    servers = lib.attrNames (
        lib.filterAttrs (
            _: host: host.config.technet.apps.shell.atuin.server.enable
        ) inputs.self.nixosConfigurations
    );
    server = lib.toLower (lib.head servers);

    clientSettings = {
        enable = true;
        forceOverwriteSettings = true;
        flags = [ "--disable-up-arrow" ];
        settings = {
            auto_sync = true;
            sync_address = "https://atuin.${server}.technet";
            sync_frequency = "5m";
            update_check = false;
        };
    };

    # Claims this host's shell for the shared history account, once per user per install.
    login = user: {
        description = "Log ${user} in to the TechNet shell history server";
        wantedBy = [ "multi-user.target" ];
        # Atuin run before Home Manager links config.toml writes a default ~/.atuin/config.toml that shadows the linked one
        wants = [
            "network-online.target"
            "home-manager-${user}.service"
        ];
        after = [
            "network-online.target"
            "home-manager-${user}.service"
        ];
        path = [ pkgs.atuin ];
        script = ''
            # Atuin keeps the session in meta.db, not a session file, so its exit code is the only login check
            if atuin status >/dev/null 2>&1; then exit 0; fi
            # The password and key come from the environment, which unlike argv no other user can read
            ATUIN_ENCRYPTION_KEY="$ATUIN_KEY" atuin login --username "$ATUIN_USERNAME"
        '';
        serviceConfig = {
            Type = "oneshot";
            User = user;
            RemainAfterExit = true;
            EnvironmentFile = config.sops.secrets.atuin_login.path;
            Restart = "on-failure"; # Allowed for oneshot, unlike always, and the only retry a host that booted off-network gets
            RestartSec = 60;
        };
    };
in
{
    options.technet.apps.shell.atuin = {
        client.enable = lib.mkEnableOption "Atuin history sync for every shell user";

        server = {
            enable = lib.mkEnableOption "the Atuin sync server every client syncs with, at atuin.<host>.technet";

            port = lib.mkOption {
                type = lib.types.port;
                default = 9410;
                description = "Loopback port the server listens on behind nginx.";
            };
        };
    };

    config = lib.mkMerge [

        # Client #####################################################################################################################################
        (lib.mkIf cfg.client.enable {
            assertions = [
                {
                    assertion = lib.length servers == 1;
                    message = "Atuin clients need exactly one host with technet.apps.shell.atuin.server.enable.";
                }
            ];

            # Unstable's newest atuin has no cached aarch64 build and takes over a day under emulation, so aarch64 keeps the cached one
            nixpkgs.overlays = [
                (final: prev: {
                    atuin =
                        if prev.stdenv.hostPlatform.isAarch64 then
                            inputs.nixpkgs-atuin.legacyPackages.${prev.stdenv.hostPlatform.system}.atuin
                        else
                            prev.atuin;
                })
            ];

            # Root-owned, since systemd reads the EnvironmentFile before dropping to the user
            sops.secrets.atuin_login.sopsFile = "${config.technet.security.sops.commonPath}/atuin.yaml";

            home-manager.users = lib.genAttrs users (user: {
                programs.atuin = clientSettings;
                home.persistence = lib.mkIf (user != "root") {
                    "/Storage/Apps/System/Atuin".directories = [ ".local/share/atuin" ];
                };
            });

            environment.persistence."/persistent".directories = lib.mkIf (lib.elem "root" users) [
                {
                    directory = "/root/.local/share/atuin";
                    user = "root";
                    group = "root";
                    mode = "0700";
                }
            ];

            systemd.services = lib.listToAttrs (
                map (user: lib.nameValuePair "atuin-login-${user}" (login user)) users
            );
        })

        # Server #####################################################################################################################################
        (lib.mkIf cfg.server.enable {
            services.atuin = {
                enable = true;
                host = "127.0.0.1";
                inherit (cfg.server) port;
                openRegistration = false;
            };

            technet.services.nginx.vhosts.atuin.port = cfg.server.port;
        })
    ];
}
