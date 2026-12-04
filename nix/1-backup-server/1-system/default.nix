{
    imports = [
        ./hardware-configuration.nix
        ./boot.nix
        ./swap.nix
        ./data-drive.nix
        ./software.nix
        ./networking.nix
        ./clevis.nix
        ./freeze-recovery.nix
    ];
}
