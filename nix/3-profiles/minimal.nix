# Minimal profile: the baseline every TechNet host (including embedded/unencrypted hosts like Freya) starts from; each flag is a default a host can override

{ config, lib, ... }:
{
    options.technet.profiles.minimal.enable = lib.mkEnableOption "the minimal baseline profile";

    config = lib.mkIf config.technet.profiles.minimal.enable {
        technet = {
            system = {
                locale.enable = lib.mkDefault true;
                dbus.enable = lib.mkDefault true;
                packages.minimal.enable = lib.mkDefault true;
                nix = {
                    flakes.enable = lib.mkDefault true;
                    attic.substitute.enable = lib.mkDefault true;
                    garbageCollection.enable = lib.mkDefault true;
                };
            };

            core = {
                fileLimits.enable = lib.mkDefault true;
                magicSysrq.enable = lib.mkDefault true;
                rebootOnPanic.enable = lib.mkDefault true;
            };

            users = {
                common.enable = lib.mkDefault true;
                root.enable = lib.mkDefault true;
                beatlink.enable = lib.mkDefault true;
            };

            security.firewall.enable = lib.mkDefault true;
            apps.cliTools.enable = lib.mkDefault true;

            services = {
                ssh.enable = lib.mkDefault true;
                xMonitor.access.enable = lib.mkDefault true;
            };
        };
    };
}
