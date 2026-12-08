# X-Nix ##############################################################################################################################################
#
# The NixOS deployment portal at nix.heimdall.technet, which runs the whole fleet's NixOS upkeep: it updates the flake, and the TechNet cache evaluates
# and builds every host's closure nightly on Heimdall, and pushes it to Attic, and each host switches once it drifts.
# Every host, Heimdall included, is switched by its own X-Nix agent (nix/5-modules/services/x-nix.nix), fetching what Heimdall built and pushed to the cache;
# Heimdall's agent dials X-Nix on the same machine, so the server answering the web runs nothing as root. The agent module carries the sudo rules.
#
{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    port = 7720;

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
    users.users."x-nix".uid = 973;
    users.groups."x-nix".gid = 964;
    imports = [ inputs.x-nix.nixosModules.default ];

    sops.secrets.x_nix_password_hash.sopsFile = "${config.technet.security.sops.path}/x-nix.yaml";

    # The key X-Nix signs its login challenge and every message to the agents with, whose public half the agents list in nix/5-modules/services/x-nix.nix.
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

    # The key the Provision page logs in to a machine being installed with, as Heimdall's agent runs the install; its public half goes in that machine's installer.
    sops.secrets.x_nix_provision_key = {
        sopsFile = "${config.technet.security.sops.path}/x-nix.yaml";
        owner = "x-nix-agent";
    };

    services.x-nix = {
        enable = true;
        inherit port;
        serverName = "heimdall";
        passwordHashFile = config.sops.secrets.x_nix_password_hash.path;
        serverKeyFile = config.sops.secrets.x_nix_server_key.path;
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
            check_update = "evaluate"; # Building all four systems before every lock bump holds an update up for half an hour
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
            host_post_switch = [ "phosh" ]; # A switch that touches phosh stops it and leaves the screen dark
            host_health_commands = [
                "sshd"
                "phosh"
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
            agent_url = "wss://nix.heimdall.technet/api/agent";
        };
        caches.technet = {
            name = "TechNet";
            # Heimdall alone, though the laptop builds about five times faster, so no build loads the laptop and builds run while it is off.
            host = [ "heimdall" ];
            flake = "technet-config";
            configurations = fleet;
            cache_url = cacheUrl;
            build_at = "04:00"; # The fleet's builds start after attic-gc at 03:00, whose database lock their uploads would contend with
            eval_workers = 2; # Each worker can hold several GB beside the builds and the services; four pushed Odin out of memory when it built
            # A hand-made build replaces the nightly one's root, so it stays rooted until deployed like that one would.
            build_root_dir = buildRoots;
            build_links = lib.genAttrs fleet lib.toLower;
            # Once fully pushed these live only in the cache, and their deploys substitute them back from it.
            drop_pushed = [
                "Heimdall"
                "Odin"
                "Ragnarok"
                "Thor"
            ];
            # A check that finds a closure the cache lacks paths of pushes it again (retry_push, on by default).
            push_command = "env XDG_CONFIG_HOME=${config.technet.system.nix.attic.push.configDir} ${pkgs.attic-client}/bin/attic push --jobs 2 technet";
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

    technet.services.nginx.vhosts.x-nix = {
        domain = "nix.heimdall.technet";
        inherit port;
    };
}
