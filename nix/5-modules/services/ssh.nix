# SSH
#
# Configures SSH for remote access and file transfers
#
# Settings
#   - Enable SSH Daemon
#   - Allow SFTP for file transfers
#   - Disable all except public key authentication
#   - Enable SSH in initrd for drive decryption
#   - Set initrd ssh authentication to my client key
#   - Set the initrd login shell to answer pending password prompts, then drop to bash
#   - Add initrd and main ssh public keys for identification
#   - Add configuration to login as root when accessing initrd and my user when accessing main ssh
#

{
    pkgs,
    config,
    lib,
    technetHosts,
    ...
}:
let
    # An interactive login answers the pending prompts first and then drops to a shell; `ssh host cmd` has no terminal and runs the command as is
    initrdLogin = pkgs.writeShellScript "initrd-login" ''
        if [ -t 0 ]; then
            ${config.boot.initrd.systemd.package}/bin/systemd-tty-ask-password-agent --query
        fi
        exec /bin/bash "$@"
    '';

    hosts = technetHosts;

    # Every name a host answers to, shared by its sshd and initrd keys
    hostNames =
        name: host:
        lib.filter (n: n != null) [
            host.addresses.lan
            host.addresses.wireguard
            "${lib.toLower name}.technet"
            (lib.toLower name)
            "${lib.toLower name}-boot"
        ];

    knownHost = name: host: key: {
        publicKey = key;
        hostNames = hostNames name host;
    };

    hostKnownHosts =
        name: host:
        lib.optionalAttrs (host.ssh.initrdHostKey != null) {
            "${lib.toLower name}-boot" = knownHost name host host.ssh.initrdHostKey;
        }
        // lib.optionalAttrs (host.ssh.hostKey != null) {
            "${lib.toLower name}" = knownHost name host host.ssh.hostKey;
        };

    hostAliases = name: host: ''

        Host ${lib.toLower name}-boot
            HostName ${host.addresses.wireguard}
            User root

        Host ${lib.toLower name}
            HostName ${host.addresses.wireguard}
            User beatlink
    '';
in
{
    options.technet.services.ssh.enable =
        lib.mkEnableOption "the SSH daemon, initrd SSH and the TechNet known hosts";

    config = lib.mkIf config.technet.services.ssh.enable {
        users.users.sshd.uid = 985;
        users.groups.sshd.gid = 983;
        # No OOMScoreAdjust here: sshd restores its saved value into every child, so the boost would follow each command run over SSH
        systemd.services.sshd.serviceConfig = {
            MemoryMin = "48M";
            CPUWeight = 1000;
            IOWeight = 1000;
        };

        services.openssh = {
            enable = true;
            allowSFTP = true;
            settings = {
                PasswordAuthentication = false;
                KbdInteractiveAuthentication = false;
                challengeResponseAuthentication = false;
                PermitRootLogin = "no";
                PerSourcePenalties = "no";
                # Default (10) is too low for X-Monitor's collector: it opens one
                # persistent SSH connection per host and runs each monitor's
                # command as a concurrent channel on it rather than a separate
                # connection, so a host with many monitors can have more than 10
                # channels open at once. Verified empirically — 15 concurrent
                # channels against the default limit left 5 failing with "open
                # failed". Raised well above the current worst case (Heimdall's
                # monitor count) with headroom for future monitors.
                MaxSessions = 50;

                # Unset, sshd never probes a peer, so a session whose client is gone lives forever. X-Monitor kills a borg monitor at its timeout and the
                # `borg serve` it started keeps running and holding its memory; on Ragnarok's 2GB those orphans accumulated past the borg slice's
                # MemoryHigh and squeezed the ARC. A live client answers these probes, so an in-flight backup is never cut short.
                ClientAliveInterval = 60;
                ClientAliveCountMax = 5;
            };
            hostKeys = [
                {
                    type = "ed25519";
                    path = "/persistent/etc/ssh/ssh_host_ed25519_key";
                }
            ];
        };
        boot.initrd = {
            network.ssh = {
                enable = true;
                authorizedKeys = [
                    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIM4GfJHxZu55mhQPpL1MqLCrS4ws/1ZUodC/QicApyGF beatlink@technet"
                ];
                hostKeys = [
                    "/persistent/etc/ssh/ssh_initrd_host_ed25519_key"
                ];
            };
            systemd = {
                users.root.shell = "${initrdLogin}";
                storePaths = [ initrdLogin ];
            };
        };
        programs.ssh = {
            enableAskPassword = false; # NixOS turns this on with X11, and its password window takes the keyboard from every other window
            knownHosts = lib.concatMapAttrs hostKnownHosts hosts // {
                "github.com" = {
                    publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl";
                    hostNames = [
                        "github.com"
                    ];
                };
            };
            extraConfig = lib.concatStrings (
                lib.mapAttrsToList hostAliases (lib.filterAttrs (_: host: host.ssh.aliases) hosts)
            );
            #startAgent = true;
        };
    };
}
