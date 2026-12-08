# Server profile: always-on headless server defaults (networkd WireGuard, Clevis unlock, and fleet agents)

{ config, lib, ... }:
{
    options.technet.profiles.server.enable = lib.mkEnableOption "the always-on server profile";

    config = lib.mkIf config.technet.profiles.server.enable {
        technet = {
            networking = {
                ethernet.enable = lib.mkDefault true;
                wireguard.networkd.enable = lib.mkDefault true;
            };

            security.clevis.enable = lib.mkDefault true;

            services = {
                xNix.agent.enable = lib.mkDefault true;
                xMonitor.agent.enable = lib.mkDefault true;
                xBackups.agent.enable = lib.mkDefault true;
            };
        };
    };
}
