# Initrd Clock #######################################################################################################################################
#
# Sets the clock over NTP in the initrd, for a host that unlocks through WireGuard. The hub refuses a handshake dated before the last one it took
# from that peer, so a reset hardware clock would otherwise keep the tunnel, and the unlock behind it, down until someone steps in.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.networking.initrdClock;
    busybox = "${pkgs.busybox}/bin/busybox";
in
{
    options.technet.networking.initrdClock = {
        enable = lib.mkEnableOption "setting the clock over NTP in the initrd";

        servers = lib.mkOption {
            type = lib.types.nonEmptyListOf lib.types.str;
            default = [
                "162.159.200.1"
                "162.159.200.123"
                "194.58.200.20"
            ];
            description = "NTP servers, as addresses, so that setting the clock does not wait on DNS: two of Cloudflare's and one of Netnod's.";
        };
    };

    config = lib.mkIf cfg.enable {
        boot.initrd.systemd = {
            storePaths = [ busybox ];

            services.initrd-clock = {
                description = "Set the clock over NTP";
                wantedBy = [ "initrd.target" ];
                after = [ "systemd-networkd.service" ];
                before = [ "initrd-switch-root.target" ];
                conflicts = [ "initrd-switch-root.target" ];
                unitConfig = {
                    DefaultDependencies = "no";
                    StartLimitIntervalSec = 0;
                };
                serviceConfig = {
                    Type = "exec"; # Never oneshot: initrd.target would wait on the network, holding up an unlock at the console
                    ExecStart = "${busybox} timeout 30 ${busybox} ntpd -n -q ${
                        lib.concatMapStringsSep " " (server: "-p ${server}") cfg.servers
                    }";
                    Restart = "on-failure";
                    RestartSec = 5;
                    SuccessExitStatus = "0 SIGTERM"; # The switch-root isolate kills a run in progress
                };
            };
        };
    };
}
