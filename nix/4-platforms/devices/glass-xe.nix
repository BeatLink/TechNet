# Google Glass Explorer Edition: stage-1 /data/nixos layout (no initrd/impermanence), BCM4330 2.4 GHz Wi-Fi, sleep, and power button

{ config, lib, ... }:
let
    cfg = config.technet.platforms.devices.glassXe;
in
{
    options.technet.platforms.devices.glassXe.enable =
        lib.mkEnableOption "the Google Glass Explorer Edition device platform";

    config = lib.mkIf cfg.enable {
        # The X-Nix agent fetches and activates systems from the cache, which the Glass flake's own image leaves out
        nix.enable = true;

        # No initrd: stage 1 lives in boot.img, so nothing can be appended to one
        boot.initrd = {
            network.ssh.enable = lib.mkForce false;
            secrets = lib.mkForce { };
        };

        # Must match the host key below, or sops decrypts nothing
        sops.age.sshKeyPaths = [ "/var/lib/ssh/ssh_host_ed25519_key" ];

        # nix-index-database ships no armv7l database
        programs.nix-index.enable = lib.mkForce false;

        # No impermanence here; without this the X-Backups agent's /persistent bind mount would shadow its cache with an empty tmpfs directory
        environment.persistence."/persistent".enable = lib.mkForce false;

        networking = {
            modemmanager.enable = false;
            networkmanager = {
                # usb0 is networkd's link to the build host and wireguard0 is networkd's tunnel; NetworkManager taking either drops it
                unmanaged = [
                    "usb0"
                    "wireguard0"
                ];
                # The BCM4330 has only been seen working on 2.4GHz; the home profile's default of 5GHz would leave the Glass offline
                ensureProfiles.profiles."TechNet Wi-Fi".wifi.band = "bg";
            };
        };

        services = {
            # The Glass keeps its host key on /var, which lives on /data; TechNet's /persistent does not exist here
            openssh.hostKeys = lib.mkForce [
                {
                    type = "ed25519";
                    path = "/var/lib/ssh/ssh_host_ed25519_key";
                }
            ];
            logind.settings.Login.HandlePowerKey = "poweroff";
        };
    };
}
