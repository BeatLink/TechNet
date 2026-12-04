# Core ###############################################################################################################################################
#
# Kernel and init tunables shared by every host: resource reservations and the nix work slice.
#

{
    imports = [
        ./resource-protection.nix
        ./nix-work.nix
    ];
}
