# Freya: the Google Glass, booting its own stage 1 from /data/nixos with no initrd, disko, impermanence or bootloader of TechNet's
# Stage A of the move onto TechNet: today's unencrypted /data layout from the Glass flake, with TechNet's tunnel, secrets, users and agents on top.

{ inputs, lib, pkgs, ... }:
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

    technet.platforms.architecture.armv7l.enable = true;
    technet.security.sops.directory = "7-freya";

    # Platform ---------------------------------------------------------------------------------------------------------------------------------------
    # The X-Nix agent fetches and activates systems from the cache, which the Glass flake's own image leaves out
    nix.enable = true;
    technet.system.nix = {
        flakes.enable = true;
        attic.substitute.enable = true;
        garbageCollection.enable = true;
    };
    technet.system = {
        locale.enable = true;
        dbus.enable = true;
        packages.minimal.enable = true;
    };
    technet.core = {
        fileLimits.enable = true;
        magicSysrq.enable = true;
        rebootOnPanic.enable = true;
    };
    technet.security.firewall.enable = true;
    technet.apps.cliTools.enable = true;

    # Users ------------------------------------------------------------------------------------------------------------------------------------------
    technet.users = {
        common.enable = true;
        root.enable = true;
        beatlink.enable = true;
    };

    # Access -----------------------------------------------------------------------------------------------------------------------------------------
    technet.services.ssh.enable = true;
    # The Glass keeps its host key on /var, which lives on /data; TechNet's /persistent does not exist here
    services.openssh.hostKeys = lib.mkForce [
        {
            type = "ed25519";
            path = "/var/lib/ssh/ssh_host_ed25519_key";
        }
    ];
    boot.initrd.network.ssh.enable = lib.mkForce false;
    # Must match the host key above, or sops decrypts nothing
    sops.age.sshKeyPaths = [ "/var/lib/ssh/ssh_host_ed25519_key" ];

    # Network ----------------------------------------------------------------------------------------------------------------------------------------
    technet.networking.wireguard.networkd.enable = true;
    technet.networking.networkManager.enable = true;
    # usb0 is networkd's link to the build host and wireguard0 is networkd's tunnel; NetworkManager taking either drops it
    networking.networkmanager.unmanaged = [
        "usb0"
        "wireguard0"
    ];
    # The BCM4330 has only been seen working on 2.4GHz; the home profile's default of 5GHz would leave the Glass offline
    networking.networkmanager.ensureProfiles.profiles."TechNet Wi-Fi".wifi.band = "bg";
    networking.modemmanager.enable = false;

    # Glass ------------------------------------------------------------------------------------------------------------------------------------------
    # Sleep after 5 minutes idle and 10 s after being taken off; the power button sits inside the frame, so a press shuts down
    glass.sleep = {
        idle = 300;
        whenRemoved = 10;
    };
    glass.batteryLog.enable = true;
    services.logind.settings.Login.HandlePowerKey = "poweroff";

    # Agents -----------------------------------------------------------------------------------------------------------------------------------------
    technet.services.xNix.agent.enable = true;
    technet.services.xBackups.agent.enable = true;
    technet.services.xMonitor = {
        agent.enable = true;
        access.enable = true;
    };
    # The agents' flakes only build for x86_64 and aarch64; cross-build them with Freya's own (x86_64 -> armv7l) package set
    services.x-nix-agent.package = pkgs.callPackage "${inputs.x-nix}/nix/agent-package.nix" { };
    services.x-backups-agent.package = pkgs.callPackage "${inputs.x-backups}/nix/agent-package.nix" { };
    services.x-monitor-agent.package = pkgs.callPackage "${inputs.x-monitor}/nix/agent-package.nix" { };
    # No impermanence here; without this the X-Backups agent's /persistent bind mount would shadow its cache with an empty tmpfs directory
    environment.persistence."/persistent".enable = lib.mkForce false;
}
