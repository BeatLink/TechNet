# X-Backups ##########################################################################################################################################
#
# The borg web platform that runs and watches the network's backups, and the agent it runs borg through on each host. The server's hosts and
# repositories are derived from every host's identity: xBackups.agentKey admits its agent, and xBackups.repositories names its repositories.
# Each passphrase is read on the backed-up host by `passphrase_command`, so none reaches the server.
#
# The agent dials out to the server and holds one WebSocket open, so nothing listens on its host. It signs in with its own ed25519 key, whose
# private half lives only in the host's x-backups-agent.yaml. It runs unprivileged as `x-backups-agent`; every borg call arrives as
# `sudo -n VAR=... borg ...`, with flock, systemd-inhibit, nice and ionice outside the sudo, so one borg rule with SETENV is all the root it gets.
#
{
    config,
    inputs,
    lib,
    pkgs,
    technetHosts,
    ...
}:
let
    cfg = config.technet.services.xBackups;

    armv7lAgent =
        pkgs.runCommand "x-backups-agent-armv7l"
            {
                nativeBuildInputs = [ pkgs.buildPackages.makeWrapper ];
                meta.mainProgram = "x-backups-agent";
            }
            ''
                mkdir -p $out/bin
                cp -r ${inputs.x-backups.packages.x86_64-linux.agent}/lib $out/lib
                chmod -R u+w $out/lib
                find $out/lib -name '*.node' -delete
                makeWrapper ${inputs.wpe-node.packages.aarch64-linux.nodejs-armv7l}/bin/node $out/bin/x-backups-agent --add-flags $out/lib/x-backups-agent/src/agent/main.ts
            '';

    self = technetHosts.${config.networking.hostName};

    # The on-disk repositories, by path, that this host lets the borg group read.
    groupReadable = map (name: self.xBackups.repositories.${name}.repo) cfg.source.groupReadable;

    # Settings shared by every repository.
    borgBackup = {
        max_age = "1d";
        cache_dir = "/var/cache/x-backups-borg";
        require_sudo = true;
        exclude = config.technet.services.borg.excludes.patterns;
        exclude_if_present = config.technet.services.borg.excludes.markers;
        exclude_caches = false;
        allow_purge = true;
        compression = "lz4";
        job_nice = 19;
        job_io_idle = true;
        inhibit_sleep = true;
        job_lock = "/run/x-backups-borg.lock";
        passphrase_command = "cat /run/secrets/borg_repo_encryption_key";
        # The sources hold nested datasets, which --one-file-system would silently leave out.
        one_file_system = false;
        archive_prefix = "backup";
        prune_after_backup = true;
        compact_after_backup = true;
        check_kinds = {
            repository = "8d";
            archives = "8d";
            extract = "32d";
            data = "32d";
        };
    };

    # When a repository's tasks run, as X-Monitor ran them: a backup every three hours, followed by a prune and a compact, a weekly check
    # of the repository and its archives on `weekday` at `hour`, and monthly extract and data checks from day `day`.
    backupTasks =
        {
            weekday,
            day,
            hour,
        }:
        {
            backup = "0 */3 * * *";
            check = [
                {
                    kind = "all";
                    schedule = "0 ${toString hour} * * ${weekday}";
                }
                {
                    kind = "extract";
                    schedule = "0 ${toString hour} ${toString day} * *";
                }
                {
                    kind = "data";
                    schedule = "0 ${toString hour} ${toString (day + 7)} * *";
                }
            ];
        };

    # A remote repository's backup server can take many minutes to answer, so it keeps a long timeout, still under its interval.
    reach =
        repo:
        if lib.hasPrefix "ssh://" repo then
            {
                interval = "1h";
                timeout = "30m";
                ssh_key = "/run/secrets/borg_repo_ssh_key"; # The host's own borg key, which is all the backup server authorizes
            }
        else
            {
                interval = "15m";
                timeout = "5m";
            };

    agents = lib.filterAttrs (_: host: host.xBackups.agentKey != null) technetHosts;

    repositories = lib.concatMapAttrs (
        name: host:
        lib.mapAttrs' (
            repoName: repository:
            lib.nameValuePair "${lib.toLower name}-${repoName}" (
                borgBackup
                // host.xBackups.settings
                // reach repository.repo
                // (removeAttrs repository [ "schedule" ])
                // {
                    host = "${lib.toLower name}.technet";
                    tasks = backupTasks repository.schedule;
                }
            )
        ) host.xBackups.repositories
    ) technetHosts;
in
{
    imports = [
        inputs.x-backups.nixosModules.default
        inputs.x-backups.nixosModules.agent
    ];

    options.technet.services.xBackups = {
        server = {
            enable = lib.mkEnableOption "the X-Backups server, which runs and watches every host's borg repositories";

            port = lib.mkOption {
                type = lib.types.port;
                default = 7710;
                description = "Port the server listens on.";
            };

            domain = lib.mkOption {
                type = lib.types.str;
                default = "backups.${lib.toLower config.networking.hostName}.technet";
                description = "HTTPS hostname for nginx.";
            };
        };

        agent = {
            enable = lib.mkEnableOption "the X-Backups agent, which runs X-Backups' borg commands on this host";

            url = lib.mkOption {
                type = lib.types.str;
                description = "WebSocket URL of the X-Backups server's agent endpoint.";
            };

            name = lib.mkOption {
                type = lib.types.str;
                default = "${lib.toLower config.networking.hostName}.technet";
                description = "Name the agent signs in as, which must match this host's entry in the server's `hosts`.";
            };
        };

        source = {
            enable = lib.mkEnableOption "what this host's own X-Backups repositories need here: their keys and the restore canary";

            groupReadable = lib.mkOption {
                type = lib.types.listOf lib.types.str;
                default = [ ];
                description = "This host's on-disk repositories, by name, that the borg group may read.";
            };
        };
    };

    config = lib.mkMerge [

        # Server #####################################################################################################################################
        (lib.mkIf cfg.server.enable {
            technet.filesystems.storage.dependents = [ "x-backups" ];

            technet.services.nginx.vhosts.x-backups = lib.mkIf config.technet.services.nginx.enable {
                inherit (cfg.server) domain port;
            };
            # The login's password hash is its own, in the host's x-backups.yaml, written by X-Backups' `npm run hash-password`.
            sops.secrets.x_backups_password_hash.sopsFile = "${config.technet.security.sops.path}/x-backups.yaml";

            # Moves the old admin's tokens and sessions to the name x-backups.yaml now gives; tokens of a vanished owner are refused
            technet.services.xAppAccounts.renames.x-backups.database = "/var/lib/x-backups/accounts.db";

            sops.secrets.x_backups_oidc_client_secret = lib.mkIf config.technet.services.authelia.enable {
                sopsFile = "${config.technet.security.sops.path}/authelia-oidc-admin-apps.yaml";
            };

            technet.services.authelia.oidc.clients.x-backups =
                lib.mkIf config.technet.services.authelia.enable
                    {
                        redirectUri = "https://${cfg.server.domain}/api/auth/oidc/callback";
                        secretDigest = "$pbkdf2-sha512$310000$x7GGFxDNbpoBO9y.JN25yw$OB6yXoi0.XNHAY3wluscqvG1TPoHyhxnxoNhBaMFlUGy26H9PI7XJ60AUFVoMknWzuBZNy4XYEH8H4nkyMutPg";
                    };

            services.x-backups = {
                enable = true;
                inherit (cfg.server) port;
                adminsFile = config.sops.secrets.x_backups_password_hash.path;
                adminName = "beatlink";
                oidc = lib.mkIf config.technet.services.authelia.enable {
                    issuer = "https://${config.technet.services.authelia.domain}";
                    clientSecretFile = config.sops.secrets.x_backups_oidc_client_secret.path;
                    redirectUrl = "https://${cfg.server.domain}/api/auth/oidc/callback";
                    label = "Authelia";
                    passwordSignIn = false;
                };

                hosts = lib.mapAttrs' (
                    name: host:
                    lib.nameValuePair "${lib.toLower name}.technet" {
                        address = "${lib.toLower name}.technet";
                        agent_public_key = host.xBackups.agentKey;
                    }
                ) agents;

                inherit repositories;
            };

            environment.persistence."/Storage/Services/X-Backups".directories = [
                "/var/lib/private/x-backups"
            ];

            # Impermanence leaves the persisted copy world-readable, exposing the job logs and archive listings to every local account
            systemd.services.x-backups.serviceConfig.ExecStartPre = [
                "+${pkgs.coreutils}/bin/chmod 0700 /Storage/Services/X-Backups"
            ];
        })

        # Source #####################################################################################################################################
        (lib.mkIf cfg.source.enable {
            sops.secrets.borg_repo_encryption_key.sopsFile = "${config.technet.security.sops.path}/borg.yaml";
            sops.secrets.borg_repo_ssh_key.sopsFile = "${config.technet.security.sops.path}/borg.yaml";

            # X-Backups restores this file from the newest archive and compares it with the live one, so its content must never change.
            systemd.tmpfiles.settings."Vigil-Canary".${self.xBackups.settings.canary_path}.f = {
                user = "root";
                group = "root";
                mode = "0644";
                argument = "Vigil restore canary";
            };

            systemd.tmpfiles.settings."Borg-Repo" = lib.mkIf (groupReadable != [ ]) (
                lib.genAttrs groupReadable (_: {
                    d = {
                        user = "root";
                        group = "borg";
                        mode = "0750";
                    };
                })
            );

            # Touches only wrong files: chgrp -R rewrites every inode on ZFS, which stalls the shingled mirror disk's pool for minutes.
            systemd.services."borg-repo-group-read" = lib.mkIf (groupReadable != [ ]) {
                description = "Give the borg group read access to this host's on-disk borg repository";
                wantedBy = [ "multi-user.target" ];
                unitConfig.RequiresMountsFor = groupReadable;
                serviceConfig.Type = "oneshot";
                script = lib.concatMapStrings (repo: ''
                    repo=${repo}
                    ${pkgs.findutils}/bin/find "$repo" -ignore_readdir_race \! -group borg \
                        -exec ${pkgs.coreutils}/bin/chgrp borg {} + || true
                    ${pkgs.findutils}/bin/find "$repo" -ignore_readdir_race -type d \! -perm -g+rx \
                        -exec ${pkgs.coreutils}/bin/chmod g+rx {} + || true
                    ${pkgs.findutils}/bin/find "$repo" -ignore_readdir_race -type f \! -perm -g+r \
                        -exec ${pkgs.coreutils}/bin/chmod g+r {} + || true
                '') groupReadable;
            };
        })

        # Agent ######################################################################################################################################
        (lib.mkIf cfg.agent.enable {
            users.users."x-backups-agent".uid = 974;
            users.groups."x-backups-agent".gid = 965;
            sops.secrets.x_backups_agent_key = {
                sopsFile = "${config.technet.security.sops.path}/x-backups-agent.yaml";
                owner = "x-backups-agent";
            };

            services.x-backups-agent = {
                enable = true;
                inherit (cfg.agent) url;
                package = lib.mkIf pkgs.stdenv.hostPlatform.isArmv7 armv7lAgent;
                host = cfg.agent.name;
                keyFile = config.sops.secrets.x_backups_agent_key.path;
                # sudo resolves `borg` on this PATH, and the sudo rule below names the system profile's borg
                path = [ "/run/current-system/sw" ];
            };

            environment.persistence."/persistent".directories = [
                {
                    directory = "/var/cache/x-backups-borg";
                    mode = "0700";
                }
            ];

            systemd.tmpfiles.settings."X-Backups-Agent"."/run/x-backups-borg.lock".f = {
                inherit (config.services.x-backups-agent) user group;
                mode = "0600";
            };

            security.polkit.extraConfig = ''
                polkit.addRule(function (action, subject) {
                    if ((action.id == "org.freedesktop.login1.inhibit-block-sleep" ||
                         action.id == "org.freedesktop.login1.inhibit-block-shutdown") &&
                        subject.user == "x-backups-agent") {
                        return polkit.Result.YES;
                    }
                });
            '';

            security.sudo.extraRules = [
                {
                    users = [ "x-backups-agent" ];
                    commands = [
                        {
                            command = "/run/current-system/sw/bin/borg *";
                            options = [
                                "NOPASSWD"
                                "SETENV"
                            ];
                        }
                    ];
                }
            ];
        })

    ];
}
