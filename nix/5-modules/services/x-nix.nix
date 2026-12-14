# X-Nix ##############################################################################################################################################
#
# NixOS deployment portal and per-host agent that updates the flake, builds every host's closure nightly into Attic, and switches hosts when they drift.
#

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.services.xNix;
    hostLower = lib.toLower config.networking.hostName;
    # X-Monitor's read-only X-Nix token; x-monitor/server.nix names the same file.
    xMonitorTokenDir = "/var/lib/x-nix-tokens";
    xMonitorTokenFile = "${xMonitorTokenDir}/x-monitor";

    # The agent flake only builds for x86_64 and aarch64; on armv7l run the x86_64 JS bundle on WPE-Node's cached armv7l Node.js.
    armv7lAgent =
        pkgs.runCommand "x-nix-agent-armv7l"
            {
                nativeBuildInputs = [ pkgs.buildPackages.makeWrapper ];
                meta.mainProgram = "x-nix-agent";
            }
            ''
                mkdir -p $out/bin
                cp -r ${inputs.x-nix.packages.x86_64-linux.agent}/lib $out/lib
                chmod -R u+w $out/lib
                find $out/lib -name '*.node' -delete
                makeWrapper ${inputs.wpe-node.packages.aarch64-linux.nodejs-armv7l}/bin/node $out/bin/x-nix-agent --add-flags $out/lib/x-nix-agent/src/agent/main.ts
            '';

    # Each host's store: X-Nix collects it daily at 03:30, between attic-gc at 03:00 and the nightly builds at 04:00, in place of the NixOS timer.
    gc = {
        collect_at = "03:30";
        max_age = "2w";
        warning = 90;
        threshold = 96;
        max_generation_age = "30d";
        gc_args = builtins.filter (a: a != "") (lib.splitString " " config.nix.gc.options);
    };

    # Each nightly build links its closure here, replacing the last one, so it stays rooted until deployed and pushed. Readable by
    # all, since X-Monitor's cache check reads the closure lists of the targets kept only in the cache.
    buildRoots = "/var/lib/x-nix-build-roots";

    # Heimdall's Attic cache, where the other hosts' closures are kept once pushed instead of in Heimdall's own store.
    cacheUrl = "https://attic.heimdall.technet/technet";

    fleet = [
        "Freya"
        "Heimdall"
        "Odin"
        "Ragnarok"
        "Thor"
    ];

    # Rolls a switch back unless X-Nix can still reach the host's agent once it has activated, and frees the Nix store database when a newer Nix
    # waits a minute to upgrade it while something such as nixd's daemon connections holds it open.
    safety = {
        magic_rollback = true;
        confirm_timeout = "2m";
        close_nix_lock_holders = true;
    };

    # A host the TechNet cache evaluates and builds nightly, whose own agent switches it once it drifts, fetching the system its build on the cache's hosts pushed.
    remote =
        name: tags:
        {
            inherit name tags;
            host = lib.toLower name;
            flake = "technet-config";
            configuration = name;
            cache = "technet";
            eval_agent = "heimdall"; # Evaluating the flake on the phone takes it out of service, so Heimdall evaluates for every remote host
            auto_switch = true;
            auto_switch_after = "0";
            host_health_commands = [ "sshd" ];
        }
        // safety;
in
{
    imports = [
        inputs.x-nix.nixosModules.agent
        inputs.x-nix.nixosModules.default
    ];

    options.technet.services.xNix = {
        agent = {
            enable = lib.mkEnableOption "the X-Nix agent, which reads, switches, collects and reboots this host for X-Nix";

            url = lib.mkOption {
                type = lib.types.str;
                default = "wss://nix.heimdall.technet/api/agent";
                description = "WebSocket URL of the X-Nix server's agent endpoint.";
            };

            checkBootSpace.enable = lib.mkEnableOption "pre-switch check requiring /boot to be under 90% full";

            pull.enable = lib.mkEnableOption "pulling and switching from GitHub after 12h if Heimdall is unreachable";
        };

        server = {
            enable = lib.mkEnableOption "the X-Nix deployment portal server";

            domain = lib.mkOption {
                type = lib.types.str;
                default = "nix.${hostLower}.technet";
                description = "HTTPS hostname for nginx.";
            };

            port = lib.mkOption {
                type = lib.types.port;
                default = 7720;
                description = "Loopback HTTP port for the X-Nix server.";
            };
        };
    };

    config = lib.mkMerge [

        # Agent ######################################################################################################################################
        (lib.mkIf cfg.agent.enable {
            users.users."x-nix-agent".uid = 971;
            users.groups."x-nix-agent".gid = 962;

            sops.secrets.x_nix_agent_key = {
                sopsFile = "${config.technet.security.sops.path}/x-nix-agent.yaml";
                owner = "x-nix-agent";
            };

            # On armv7l only git and ssh: nix-diff (Haskell, a cross GHC), nix-eval-jobs and nixos-anywhere would be cross-built for a host that
            # never evaluates, builds or provisions; without nix-diff the agent notes it and skips the derivation diff before a switch
            systemd.services.x-nix-agent.path = lib.mkIf pkgs.stdenv.hostPlatform.isArmv7 (
                lib.mkForce (
                    [
                        "/run/wrappers"
                        "/run/current-system/sw"
                        pkgs.git
                        pkgs.openssh
                    ]
                    ++ config.services.x-nix-agent.path
                )
            );

            services.x-nix-agent = {
                enable = true;
                inherit (cfg.agent) url;
                package = lib.mkIf pkgs.stdenv.hostPlatform.isArmv7 armv7lAgent;
                keyFile = config.sops.secrets.x_nix_agent_key.path;
                # The checks and commands a switch runs here, which the X-Nix server names but never sends as text; hosts add their own.
                switchCommands = {
                    healthCommands.sshd = "systemctl is-active --quiet sshd.service";
                    preSwitchChecks.boot-space = lib.mkIf cfg.agent.checkBootSpace.enable "test \"$(df --output=pcent /boot | tail -1 | tr -dc 0-9)\" -lt 90";
                };
                pull = lib.mkIf cfg.agent.pull.enable {
                    enable = true;
                    remotes = [
                        {
                            url = "https://github.com/BeatLink/TechNet.git";
                            branch = "main";
                        }
                    ];
                    after = "12h";
                    configuration = config.networking.hostName;
                    rebuildArgs = [ "--no-write-lock-file" ];
                    allowedSignersFile = ../../6-lib/allowed-signers;
                };
                # The agent refuses a server that does not sign with this key, Heimdall's x-nix-server-key.yaml; a rotation lists the new line beside this one first.
                serverPublicKeys = [
                    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJt/w3UoBWUZ16g4i7miu7FYY2aiujPJhBd98TGwNlBX x-nix-server"
                ];
            };
        })

        # Server #####################################################################################################################################
        (lib.mkIf cfg.server.enable {
            users.users."x-nix".uid = 973;
            users.groups."x-nix".gid = 964;

            # X-Monitor's read-only X-Nix token, made once on this host and read only by the two services; it never leaves it.
            users.groups.x-nix-tokens.gid = 949;
            users.users."x-nix".extraGroups = [ "x-nix-tokens" ];
            users.users.${config.services.x-monitor.user}.extraGroups =
                lib.mkIf config.services.x-monitor.enable
                    [ "x-nix-tokens" ];
            systemd.services.x-nix-monitor-token = {
                description = "Make X-Monitor's X-Nix token once";
                wantedBy = [ "x-nix.service" ] ++ lib.optional config.services.x-monitor.enable "x-monitor.service";
                before = [ "x-nix.service" ] ++ lib.optional config.services.x-monitor.enable "x-monitor.service";
                path = [ pkgs.coreutils ];
                serviceConfig = {
                    Type = "oneshot";
                    RemainAfterExit = true;
                    UMask = "0077";
                };
                script = ''
                    install -d -m 0750 -o root -g x-nix-tokens ${xMonitorTokenDir}
                    file=${xMonitorTokenFile}
                    if [ ! -s "$file" ]; then
                        tmp=$(mktemp "$file.XXXXXX")
                        printf 'xn_%s\n' "$(od -An -N32 -tx1 /dev/urandom | tr -d ' \n')" > "$tmp"
                        chgrp x-nix-tokens "$tmp"
                        chmod 0640 "$tmp"
                        mv "$tmp" "$file"
                    fi
                '';
            };

            sops.secrets.x_nix_password_hash.sopsFile = "${config.technet.security.sops.path}/x-nix.yaml";

            # The key X-Nix signs its login challenge and every message to the agents with, whose public half the agents list above.
            sops.secrets.x_nix_server_key.sopsFile = "${config.technet.security.sops.path}/x-nix-server-key.yaml";

            # Write deploy key on the TechNet repo that Update Flake pushes the new lock with, as Heimdall's agent runs it.
            sops.secrets.x_monitor_flake_deploy_key = {
                sopsFile = "${config.technet.security.sops.path}/x-monitor.yaml";
                owner = "x-nix-agent";
            };

            # The key Update Flake signs its commits with, listed in allowed-signers, so Odin's pull mode can deploy the heads X-Nix pushes.
            sops.secrets.x_nix_commit_signing_key = {
                sopsFile = "${config.technet.security.sops.path}/x-nix-signing.yaml";
                owner = "x-nix-agent";
            };

            # The GitHub token's nix.conf include again, readable by Heimdall's agent, so updating the flake does not run into the API's rate limit for anonymous callers.
            sops.secrets.x_nix_github_access_token_conf = {
                sopsFile = "${config.technet.security.sops.commonPath}/github.yaml";
                key = "github_access_token_conf";
                owner = "x-nix-agent";
            };

            # The private key of the x-nix-technet GitHub App, which opens Update Flake's pull requests on TechNet.
            sops.secrets.x_nix_github_app_key = {
                sopsFile = "${config.technet.security.sops.path}/x-nix.yaml";
                owner = "x-nix-agent";
            };

            # The key the Provision page logs in to a machine being installed with, as Heimdall's agent runs the install; its public half goes in that machine's installer.
            sops.secrets.x_nix_provision_key = {
                sopsFile = "${config.technet.security.sops.path}/x-nix.yaml";
                owner = "x-nix-agent";
            };

            # Moves the old admin's tokens and sessions to the name x-nix.yaml now gives; tokens of a vanished owner are refused
            technet.services.xAppAccounts.renames.x-nix.database = "/var/lib/x-nix/accounts.db";

            sops.secrets.x_nix_oidc_client_secret = lib.mkIf config.technet.services.authelia.enable {
                sopsFile = "${config.technet.security.sops.path}/authelia-oidc-admin-apps.yaml";
            };

            technet.services.authelia.oidc.clients.x-nix = lib.mkIf config.technet.services.authelia.enable {
                redirectUri = "https://${cfg.server.domain}/api/auth/oidc/callback";
                secretDigest = "$pbkdf2-sha512$310000$EHGeT75zbQoe8OcyEdd81Q$3n0.eJk/j/VRUxMx.DgnZd0Pit2vfBiohhwGKoN79fMInxAnWc8sJyt7BlfNCleLZzUw7FCkkaJuaK3bSzqXxA";
            };

            services.x-nix = {
                enable = true;
                inherit (cfg.server) port;
                serverName = hostLower;
                adminsFile = config.sops.secrets.x_nix_password_hash.path;
                oidc = lib.mkIf config.technet.services.authelia.enable {
                    issuer = "https://${config.technet.services.authelia.domain}";
                    clientSecretFile = config.sops.secrets.x_nix_oidc_client_secret.path;
                    redirectUrl = "https://${cfg.server.domain}/api/auth/oidc/callback";
                    label = "Authelia";
                    passwordSignIn = false;
                };
                serverKeyFile = config.sops.secrets.x_nix_server_key.path;
                # X-Nix reaches GitHub as the x-nix-technet App, minting its tokens itself; systemd hands the server the key, so the secret keeps its owner.
                githubApp = {
                    id = 6203315;
                    keyFile = config.sops.secrets.x_nix_github_app_key.path;
                };
                # A host switched by hand from a checkout is switched to the target like any host behind, rather than held until switched once by hand.
                unknownSystem = "replace";
                tokens = [
                    {
                        name = "x-monitor";
                        scope = "read";
                        token_file = xMonitorTokenFile;
                    }
                ];
                # Each agent's key, whose private half is in that host's x-nix-agent.yaml.
                hosts = {
                    heimdall = {
                        agent_key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJBLvJeqLMrvGVmcrJH5bMVBQkt9TEIS+jfEGGNrLhD/ x-nix-agent-heimdall";
                        inherit gc;
                    };
                    odin = {
                        agent_key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAQiMXi+0bu88Gkiuh+jXXEWROogQ0Uj/icnNZbAQrmJ x-nix-agent-odin";
                        inherit gc;
                    };
                    freya = {
                        agent_key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIA/bWjP11+uVho1jftSS1LVDvXVSPBrbZVCK3d/1muxr x-nix-agent-freya";
                        inherit gc;
                    };
                    ragnarok = {
                        agent_key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGt5YJVNXiS5IiS4D3eCcD5BhqE3oJGcW4pxy1bnlzjA x-nix-agent-ragnarok";
                        inherit gc;
                    };
                    thor = {
                        agent_key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPrMmoZrvzNQGTQbvP3WYgROY2vjM6zQD4nJL4XsqQJA x-nix-agent-thor";
                        wake_on_lan = {
                            mac = "02:ba:38:78:9f:56";
                            broadcast = "192.168.0.255";
                            screen_off = "sudo -n -u beatlink /run/current-system/sw/bin/screen-off"; # The phone lights its screen as it wakes; a job turns it back off
                        };
                        interval = "30m"; # The phone wakes on battery only every half hour
                        inherit gc;
                    };
                };
                flakes.technet-config = {
                    name = "TechNet";
                    url = config.technet.system.nix.flake;
                    update_at = "02:00";
                    push_ssh_key = config.sops.secrets.x_monitor_flake_deploy_key.path; # Lives on Heimdall alone, which updates the flake for the whole fleet
                    commit_signing_key = config.sops.secrets.x_nix_commit_signing_key.path;
                    access_tokens_file = config.sops.secrets.x_nix_github_access_token_conf.path;
                    land_update = "pull_request";
                    merge_pull_request = "squash";
                    github_app_id = 6203315;
                    github_app_key_file = config.sops.secrets.x_nix_github_app_key.path;
                    # Only my own repositories update the flake as soon as they move; everything upstream waits for update_at.
                    watch_inputs = [
                        "app-separators"
                        "battery-guardian"
                        "battletime"
                        "blockurl"
                        "calibre-web-nextgen"
                        "claude-chat-manager"
                        "codex"
                        "comet"
                        "context"
                        "glass"
                        "gmusicbrowser"
                        "halon"
                        "ir-experiments"
                        "linux-sidebar"
                        "lnxlink"
                        "nixtool"
                        "pinephone-charge"
                        "pinephone-kernel"
                        "playitslowly"
                        "tray-drawer"
                        "waypipe-desktop"
                        "web-greeter"
                        "x-backups"
                        "x-control"
                        "x-monitor"
                        "x-music"
                        "x-nix"
                        "x-plymouth"
                        "x-tasks"
                    ];
                };
                deployments.heimdall = {
                    name = "Heimdall";
                    tags = [ "server" ];
                    flake = "technet-config";
                    configuration = "Heimdall";
                    cache = "technet";
                    rebuild_args = [
                        "--no-write-lock-file"
                        "-L"
                    ];
                    auto_switch = true;
                    auto_switch_after = "0";
                    host_pre_switch_checks = [ "boot-space" ];
                    host_health_commands = [
                        "nginx"
                        "sshd"
                        "atticd"
                    ];
                }
                // safety;
                deployments.freya = remote "Freya" [ "arm" ];
                deployments.odin = remote "Odin" [ "desktop" ];
                deployments.ragnarok = remote "Ragnarok" [ "backup" ];
                deployments.thor = remote "Thor" [ "arm" ] // {
                    interval = "30m"; # The phone wakes on battery only every half hour
                    host_post_switch = [ "shell" ]; # A switch that touches the shell stops it and leaves the screen dark
                    host_health_commands = [
                        "sshd"
                        "shell"
                    ];
                };
                fleet = {
                    stages = [
                        "@arm"
                        "@backup"
                        "@desktop"
                        "@server"
                    ];
                    # Each automatic switch goes ahead on its own, rather than waiting for every earlier stage's hosts, such as the often-off phone and laptop.
                    auto_switch_staged = false;
                };
                provisioning = {
                    ssh_key = config.sops.secrets.x_nix_provision_key.path;
                    agent_url = "wss://${cfg.server.domain}/api/agent";
                };
                caches.technet = {
                    name = "TechNet";
                    # Heimdall alone, though the laptop builds about five times faster, so no build loads the laptop and builds run while it is off.
                    host = [ "heimdall" ];
                    flake = "technet-config";
                    configurations = fleet;
                    cache_url = cacheUrl;
                    build_at = "04:00"; # The fleet's builds start after attic-gc at 03:00, whose database lock their uploads would contend with
                    build_pending = true;
                    eval_workers = 2; # Each worker can hold several GB beside the builds and the services; four pushed Odin out of memory when it built
                    # A hand-made build replaces the nightly one's root, so it stays rooted until deployed like that one would.
                    build_root_dir = buildRoots;
                    build_links = lib.genAttrs fleet lib.toLower;
                    # Once fully pushed these live only in the cache, and their deploys substitute them back from it.
                    drop_pushed = [
                        "Freya"
                        "Heimdall"
                        "Odin"
                        "Ragnarok"
                        "Thor"
                    ];
                    # A check that finds a closure the cache lacks paths of pushes it again (retry_push, on by default).
                    push_command = "env XDG_CONFIG_HOME=${config.technet.system.nix.attic.push.configDir} ${pkgs.attic-client}/bin/attic push --jobs 2 technet";
                    gc_unit = lib.mkIf config.technet.services.attic.gc.enable "attic-gc.service";
                    retention = lib.mkIf config.services.atticd.enable config.services.atticd.settings.garbage-collection.default-retention-period;
                    storage_path = "/Storage/Services/Attic";
                };
            };

            systemd.tmpfiles.settings."X-Nix".${buildRoots}.d = {
                user = "x-nix-agent";
                group = "x-nix-agent";
                mode = "0755";
            };

            environment.persistence."/Storage/Services/X-Nix".directories = [
                {
                    directory = "/var/lib/x-nix";
                    user = "x-nix";
                    group = "x-nix";
                    mode = "0700";
                }
                {
                    directory = buildRoots;
                    user = "x-nix-agent";
                    group = "x-nix-agent";
                    mode = "0755";
                }
                # The agent's long runs and switch folders, so a switch running across a reboot is still followed.
                {
                    directory = "/var/lib/x-nix-agent";
                    user = "x-nix-agent";
                    group = "x-nix-agent";
                    mode = "0700";
                }
                # The links that keep install media in the store, which the agent makes and X-Nix removes.
                {
                    directory = "/var/lib/x-nix-media";
                    user = "x-nix-agent";
                    group = "x-nix";
                    mode = "0770";
                }
            ];

            technet.services.nginx.vhosts.x-nix = lib.mkIf config.technet.services.nginx.enable {
                inherit (cfg.server) domain port;
            };
        })
    ];
}
