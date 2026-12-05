# Package Policy #####################################################################################################################################
#
# Which packages a host may install and which it gets without asking.
#

{ config, lib, ... }:
let
    cfg = config.technet.system.packages;
in
{
    options.technet.system.packages = {
        unfree.enable = lib.mkEnableOption "installing unfree packages";
        minimal.enable = lib.mkEnableOption "dropping the NixOS default package set, so the host carries only what it declares";
    };

    config = lib.mkMerge [
        (lib.mkIf cfg.unfree.enable {
            nixpkgs.config.allowUnfree = true;
        })

        (lib.mkIf cfg.minimal.enable {
            environment.defaultPackages = lib.mkForce [ ];
        })
    ];
}
