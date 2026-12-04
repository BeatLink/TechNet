# TechNet host builders: every host under nix/hosts becomes a nixosConfiguration with no flake.nix edit

{ inputs }:
let
    inherit (inputs.nixpkgs) lib;
in
rec {
    # Builds one NixOS system from a host module, injecting the modules and specialArgs every host shares.
    mkHost =
        hostModule:
        lib.nixosSystem {
            specialArgs = { inherit inputs; };
            modules = [
                { home-manager.extraSpecialArgs = { inherit inputs; }; }
                inputs.nix-index-database.nixosModules.nix-index
                inputs.disko.nixosModules.disko
                inputs.impermanence.nixosModules.impermanence
                inputs.sops-nix.nixosModules.sops
                inputs.home-manager.nixosModules.home-manager
                ../modules
                ../profiles
                ../platforms
                ../users
                hostModule
            ];
        };

    # Builds every folder in dir as a host named after the folder.
    mkHosts =
        dir:
        lib.mapAttrs (name: _: mkHost (dir + "/${name}")) (
            lib.filterAttrs (_: type: type == "directory") (builtins.readDir dir)
        );
}
