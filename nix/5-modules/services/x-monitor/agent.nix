# X-Monitor Agent ####################################################################################################################################
#
# Everything X-Monitor needs on a monitored host: the agent it collects through, the SSH login it falls back to, and the sudo rules both run under.
#
# The agent dials outward to Heimdall and holds one WebSocket open, carrying both the commands X-Monitor's monitors run here and the events it watches
# locally (journal follow, fast local sampling) and pushes the moment they happen. Nothing listens on this host: the agent opens no port, and signs in
# with this host's own key.
#
# The agent allows plain ws:// only to its own machine, so other hosts dial wss:// through Heimdall's nginx. That certificate is signed by the TechNet
# root CA, which Node does not read from the system store unless NODE_EXTRA_CA_CERTS points at it.
#
# The `x-monitor-access` SSH login is no longer on the collection path. It stays configured as a fallback — an agent that cannot connect takes its host's
# monitors down with it, and re-adding SSH access to a host you can no longer see is the wrong order of operations. Remove it once the agents have
# proven themselves.
#
# The agent runs unprivileged as `x-monitor-agent`, with the same group memberships and the same scoped NOPASSWD sudo rules `x-monitor-access` has. Those
# rules do not become unnecessary under the agent — smartctl needs root either way — so the alternative to this list is a root daemon, which is worse.
#
{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.services.xMonitor;

    caBundle = "/etc/ssl/certs/ca-certificates.crt"; # The system bundle, which carries the TechNet root CA

    armv7lAgent =
        pkgs.runCommand "x-monitor-agent-armv7l"
            {
                nativeBuildInputs = [ pkgs.buildPackages.makeWrapper ];
                meta.mainProgram = "x-monitor-agent";
            }
            ''
                mkdir -p $out/bin
                cp -r ${inputs.x-monitor.packages.x86_64-linux.agent}/lib $out/lib
                chmod -R u+w $out/lib
                find $out/lib -name '*.node' -delete
                makeWrapper ${inputs.wpe-node.packages.aarch64-linux.nodejs-armv7l}/bin/node $out/bin/x-monitor-agent --add-flags $out/lib/x-monitor-agent/src/agent/main.ts
            '';

    # A borg poll carries its deadline inside the sudo, so sudo matches `timeout` rather than `borg` and the plain borg rule below never fires. One spec
    # per digit count, because a `*` in place of the seconds would span the space after them and let any command follow.
    borgDeadlineRules =
        map
            (seconds: {
                command = "/run/current-system/sw/bin/timeout -k 5 ${seconds} borg *";
                options = [
                    "NOPASSWD"
                    "SETENV"
                ];
            })
            [
                "[0-9]"
                "[0-9][0-9]"
                "[0-9][0-9][0-9]"
                "[0-9][0-9][0-9][0-9]"
                "[0-9][0-9][0-9][0-9][0-9]"
            ];
in
{
    imports = [ inputs.x-monitor.nixosModules.agent ];

    options.technet.services.xMonitor = {
        agent = {
            enable = lib.mkEnableOption "the X-Monitor agent, which runs X-Monitor's monitors on this host";

            url = lib.mkOption {
                type = lib.types.str;
                default = "wss://monitor.heimdall.technet/api/agent/ws";
                description = "WebSocket URL of the X-Monitor server's agent endpoint.";
            };

            desktop.enable = lib.mkEnableOption "the desktop agent, which shows X-Monitor's notifications on this host's desktop";
        };

        access.enable = lib.mkEnableOption "the x-monitor-access SSH fallback login and the sudo rules both X-Monitor transports run under";
    };

    config = lib.mkMerge [

        # Agent ######################################################################################################################################
        (lib.mkIf cfg.agent.enable {
            users.users."x-monitor-agent".uid = 975;
            users.groups."x-monitor-agent".gid = 968;

            # The agent's private signing key, held only by this host; the X-Monitor server checks it against the public key it lists.
            sops.secrets.x_monitor_agent_key = {
                sopsFile = "${config.technet.security.sops.path}/x-monitor-agent.yaml";
                owner = "x-monitor-agent";
            };

            services.x-monitor-agent = {
                enable = true;
                inherit (cfg.agent) url;
                package = lib.mkIf pkgs.stdenv.hostPlatform.isArmv7 armv7lAgent;
                id = lib.toLower config.networking.hostName;
                keyFile = config.sops.secrets.x_monitor_agent_key.path;

                # Same memberships `x-monitor-access` holds, since the monitors run the same commands: borg repo reads for backup health, and the journal for
                # unit status and for the agent's own journal watchers.
                extraGroups = [
                    "borg"
                    "borg-job-lock"
                    "systemd-journal"
                    "x-monitor-credentials"
                ];

                # Monitors send plain shell, and over SSH they resolved against the host's system profile. Handing the agent that same profile keeps all 98
                # migrated monitors resolving exactly what they resolved before, rather than making each one's tools an explicit dependency here.
                path = [
                    "/run/current-system/sw"
                    pkgs.git # nix shells out to git to fetch git inputs while evaluating the flake
                    pkgs.nmap # The vuln_scan monitors sweep the other hosts from here
                ];
            };

            # Desktop Notifications ##################################################################################################################
            sops.secrets.x_monitor_agent_desktop_key = lib.mkIf cfg.agent.desktop.enable {
                sopsFile = "${config.technet.security.sops.path}/x-monitor-agent.yaml";
                owner = "beatlink";
            };

            systemd.user.services.x-monitor-agent-desktop.environment.NODE_EXTRA_CA_CERTS = lib.mkIf cfg.agent.desktop.enable caBundle;

            services.x-monitor-agent.desktop = lib.mkIf cfg.agent.desktop.enable {
                enable = true;
                id = "${lib.toLower config.networking.hostName}-desktop";
                keyFile = config.sops.secrets.x_monitor_agent_desktop_key.path;
            };

            systemd.services.x-monitor-agent = {
                environment.HOME = "/var/lib/x-monitor-agent"; # nix and the detached job workdirs write under $HOME; the default /var/empty is immutable
                environment.NODE_EXTRA_CA_CERTS = caBundle;
                serviceConfig = {
                    StateDirectory = "x-monitor-agent";
                    ProtectHome = lib.mkForce false; # true hides /home from borg source paths and makes /root read-only for the rebuild's nix cache

                    # Contention-only. A CPUQuota of 200% was here and had to go: it throttled the agent 679 times on Odin and 1625 on Heimdall, and every
                    # monitor command runs under a deadline, so starving this is how a healthy host starts reporting timeouts. What made the ceiling look
                    # necessary was borg polls that never terminated, and that was a X-Monitor bug -- an unprivileged agent cannot kill what sudo started, so
                    # the timeout it reported was never enforced. Fixed upstream in 64729f9; the deadline now sits inside the sudo.
                    Nice = 10;
                    CPUWeight = 40;
                };
            };
        })

        # Sleep Inhibitor ############################################################################################################################
        (lib.mkIf cfg.agent.enable {
            security.polkit.extraConfig = ''
                polkit.addRule(function (action, subject) {
                    if ((action.id == "org.freedesktop.login1.inhibit-block-sleep" ||
                         action.id == "org.freedesktop.login1.inhibit-block-shutdown") &&
                        subject.user == "x-monitor-agent") {
                        return polkit.Result.YES;
                    }
                });
            '';
        })

        # SSH Fallback Login #########################################################################################################################
        (lib.mkIf cfg.access.enable {
            users.users."x-monitor-access".uid = 976;
            users.groups."x-monitor-access".gid = 969;
            users.groups."x-monitor-credentials".gid = 967;
            users = {
                groups."x-monitor-access" = { };

                # Read access to the credentials monitors `cat` on the target host (API tokens, service passwords). Held by both transports, because
                # which user runs that `cat` is exactly what changes between them.
                groups."x-monitor-credentials" = { };
                users."x-monitor-access" = {
                    isSystemUser = true;
                    description = "X-Monitor monitor (remote login account)";
                    group = "x-monitor-access";
                    shell = "/run/current-system/sw/bin/bash"; # borg and systemctl run over SSH exec, which needs a shell
                    extraGroups = [
                        "borg" # Read access to borg repos for backup health checks
                        "systemd-journal" # Read systemd service status and logs
                        "x-monitor-credentials" # Read the per-service credentials monitors cat on the target
                    ];
                    openssh.authorizedKeys.keys = [
                        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAID6oDtIndxb2aJJFhl3+xU+4nuVUQQrzcWOLX+RslJU/ vigil@technet"
                    ];
                };
            };
        })

        # Sudo Scope #################################################################################################################################
        (lib.mkIf cfg.access.enable {
            security.sudo.extraRules = [
                {
                    users = [
                        "x-monitor-access" # SSH transport (fallback)
                        "x-monitor-agent" # Agent transport (primary)
                    ];
                    commands = [
                        # Never add the python3 heredoc helper, since sudoers matches argv rather than the script body and it would grant arbitrary root
                        {
                            command = "/run/current-system/sw/bin/systemctl start *";
                            options = [ "NOPASSWD" ];
                        }
                        {
                            command = "/run/current-system/sw/bin/systemctl stop *";
                            options = [ "NOPASSWD" ];
                        }
                        {
                            command = "/run/current-system/sw/bin/systemctl restart *";
                            options = [ "NOPASSWD" ];
                        }
                        {
                            command = "/run/current-system/sw/bin/systemctl enable *";
                            options = [ "NOPASSWD" ];
                        }
                        {
                            command = "/run/current-system/sw/bin/systemctl disable *";
                            options = [ "NOPASSWD" ];
                        }
                        {
                            command = "/run/current-system/sw/bin/systemctl daemon-reload";
                            options = [ "NOPASSWD" ];
                        }
                        {
                            command = "/run/current-system/sw/bin/systemctl cat *";
                            options = [ "NOPASSWD" ];
                        }
                        {
                            command = "/run/current-system/sw/bin/systemctl status *";
                            options = [ "NOPASSWD" ];
                        }
                        {
                            command = "/run/current-system/sw/bin/systemctl show *";
                            options = [ "NOPASSWD" ];
                        }
                        {
                            command = "/run/current-system/sw/bin/smartctl -H *";
                            options = [ "NOPASSWD" ];
                        }
                        {
                            command = "/run/current-system/sw/bin/smartctl -H -d sat *";
                            options = [ "NOPASSWD" ];
                        }
                        # Covers the unbounded runs only — a poll arrives wrapped in a deadline and matches borgDeadlineRules instead
                        {
                            command = "/run/current-system/sw/bin/borg *";
                            options = [
                                "NOPASSWD"
                                "SETENV"
                            ];
                        }
                    ]
                    ++ borgDeadlineRules;
                }
            ];
        })
    ];
}
