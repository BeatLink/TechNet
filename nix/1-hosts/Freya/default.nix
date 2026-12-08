# Freya: the Google Glass, booting its own stage 1 from /data/nixos with no initrd, disko, impermanence or bootloader of TechNet's
# Stage A of the move onto TechNet: today's unencrypted /data layout from the Glass flake, with TechNet's tunnel, secrets, users and agents on top.

{ inputs, lib, pkgs, ... }:
let
    nodejs = inputs.wpe-node.packages.aarch64-linux.nodejs-armv7l;
    armv7lAgent =
        flake: name:
        pkgs.runCommand "${name}-armv7l" {
            nativeBuildInputs = [ pkgs.buildPackages.makeWrapper ];
            meta.mainProgram = name;
        } ''
            mkdir -p $out/bin
            cp -r ${flake.packages.x86_64-linux.agent}/lib $out/lib
            chmod -R u+w $out/lib
            find $out/lib -name '*.node' -delete
            makeWrapper ${nodejs}/bin/node $out/bin/${name} --add-flags $out/lib/${name}/src/agent/main.ts
        '';
in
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
    technet.services.xBackups.agent = {
        enable = true;
        url = "wss://backups.heimdall.technet/api/agent";
    };
    technet.services.xMonitor = {
        agent.enable = true;
        access.enable = true;
    };
    # The agents' flakes only build for x86_64 and aarch64. They are plain JavaScript, so Freya runs the x86_64 builds on WPE-Node's armv7l Node.js
    # (cached), with any prebuilt native addons removed (their packages fall back to JavaScript)
    services.x-nix-agent.package = armv7lAgent inputs.x-nix "x-nix-agent";
    services.x-backups-agent.package = armv7lAgent inputs.x-backups "x-backups-agent";
    services.x-monitor-agent.package = armv7lAgent inputs.x-monitor "x-monitor-agent";
    # No initrd: stage 1 lives in boot.img, so nothing can be appended to one
    boot.initrd.secrets = lib.mkForce { };
    # nix-index-database ships no armv7l database
    programs.nix-index.enable = lib.mkForce false;
    # No impermanence here; without this the X-Backups agent's /persistent bind mount would shadow its cache with an empty tmpfs directory
    environment.persistence."/persistent".enable = lib.mkForce false;
}
