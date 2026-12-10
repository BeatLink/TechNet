# Freya identity: the Google Glass (Explorer Edition XE-C), coming on board; its NixOS system is still being brought up

{
    technet.host = {
        addresses = {
            lan = "192.168.0.8";
            wireguard = "10.100.100.7";
            mac = "fc:4d:d4:cf:4c:b8";
        };
        wireguard.publicKey = "S6sFSgVR1Tri6DRk3RlkitsDofnTteTbHLpUHnyMHAQ=";
        ssh = {
            hostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINKkGcnWp1anYD0WvIchXqWSE2psWGgIjQcIF4w0qWIW";
            # Stage B: the unlock initrd's sshd (USB gadget and Wi-Fi), the passphrase fallback when tang is out of reach
            initrdHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDpkCO6QMntJtYQgUU4KUi+QH8k6IINingfrIewHA7OG";
        };
        xBackups.agentKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJtprNSOLq7EAMG5GGqxfBEFlG3LigtFqSDYHonr4Muh x-backups-agent-freya";
    };
}
