# Freya: the Google Glass, booting its own stage 1 from /data/nixos with no initrd, disko, impermanence or bootloader of TechNet's
# Stage A of the move onto TechNet: today's unencrypted /data layout from the Glass flake, with TechNet's tunnel, secrets, users and agents on top.

{ inputs, pkgs, ... }:
{
    imports = [
        ./identity.nix
        inputs.glass.nixosModules.default
        inputs.glass.nixosModules.base
        inputs.glass.nixosModules.usbGadget
        inputs.glass.nixosModules.showcase
    ];

    networking.hostName = "Freya";
    system.stateVersion = "26.05"; # Don't change unless reinstalled

    # Sleep after 5 minutes idle and 10 s after being taken off
    glass = {
        sleep = {
            idle = 300;
            whenRemoved = 10;
        };
        batteryLog.enable = true;
    };

    # X-DE's shell (WebKit) needs fontconfig and Noto Sans; only that family of Noto, plus colour emoji
    fonts = {
        fontconfig.enable = true;
        packages = [
            (pkgs.noto-fonts.override { variants = [ "NotoSans" ]; })
            pkgs.noto-fonts-color-emoji
        ];
    };

    technet = {
        platforms = {
            architecture.armv7l.enable = true;
            devices.glassXe.enable = true;
        };
        profiles.minimal.enable = true;

        security.sops.directory = "7-freya";

        networking = {
            wireguard.networkd.enable = true;
            networkManager.enable = true;
        };

        services = {
            xNix.agent.enable = true;
            xBackups.agent = {
                enable = true;
                url = "wss://backups.heimdall.technet/api/agent";
            };
            xMonitor.agent.enable = true;
        };
    };
}
