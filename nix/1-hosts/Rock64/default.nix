# Rock64: the spare ARM board, kept buildable but not deployed

{
    imports = [
        ../../6-rock64
    ];

    networking.hostName = "Rock64";

    technet.profiles.standard.enable = true;
    technet.system.journal.frequentSync.enable = true;
    technet.filesystems = {
        root.backend = "btrfs-luks";
        swap.type = "zswap"; # In front of the encrypted swap partition in 6-rock64's root-drive-disko.nix
    };
    technet.profiles.desktop.enable = true;
    technet.boot.systemdBoot.enable = true;
    nixpkgs.hostPlatform = "aarch64-linux";
}
