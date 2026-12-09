# TechNet host builders: every host under nix/1-hosts becomes a nixosConfiguration with no flake.nix edit

{ inputs }:
let
    inherit (inputs.nixpkgs) lib;

    hostDirs =
        dir: lib.attrNames (lib.filterAttrs (_: type: type == "directory") (builtins.readDir dir));

    identity =
        path:
        (lib.evalModules {
            modules = [
                ../5-modules/system/host.nix
                path
            ];
        }).config.technet.host;

    identitiesIn =
        path: name:
        if builtins.pathExists (path + "/identity.nix") then
            { ${name} = identity (path + "/identity.nix"); }
        else if builtins.pathExists (path + "/default.nix") then
            { }
        else
            lib.foldl' (acc: child: acc // identitiesIn (path + "/${child}") child) { } (hostDirs path);
in
rec {
    # Reads every identity.nix under dir into its technet.host values, keyed by folder name, without evaluating any NixOS system; a folder with
    # neither identity.nix nor default.nix is a group, such as IoT, whose folders are read the same way.
    hostIdentities =
        dir: lib.foldl' (acc: name: acc // identitiesIn (dir + "/${name}") name) { } (hostDirs dir);

    # Builds one NixOS system from a host module, injecting the modules and specialArgs every host shares.
    # A host folder with a nixpkgs.nix ({ inputs }: <nixpkgs input>) builds on that nixpkgs instead of TechNet's, such as Freya on the
    # revision glass-xe-nixos's armv7l binary cache was built from.
    mkHost =
        hostModule:
        let
            pinned = hostModule + "/nixpkgs.nix";
            nixpkgs = if builtins.pathExists pinned then import pinned { inherit inputs; } else inputs.nixpkgs;
        in
        nixpkgs.lib.nixosSystem {
            specialArgs = {
                inherit inputs;
                technetHosts = hostIdentities ../1-hosts;
            };
            modules = [
                { home-manager.extraSpecialArgs = { inherit inputs; }; }
                inputs.nix-index-database.nixosModules.nix-index
                inputs.disko.nixosModules.disko
                inputs.impermanence.nixosModules.impermanence
                inputs.sops-nix.nixosModules.sops
                inputs.home-manager.nixosModules.home-manager
                inputs.x-plymouth.nixosModules.default
                inputs.nixtool.nixosModules.default
                inputs.ir-experiments.nixosModules.default
                ../5-modules
                ../3-profiles
                ../4-platforms
                ../2-users
                hostModule
            ];
        };

    # Builds every folder in dir that has a default.nix as a host named after the folder; a folder with only identity.nix is a device, not a system.
    mkHosts =
        dir:
        lib.genAttrs (lib.filter (name: builtins.pathExists (dir + "/${name}/default.nix")) (
            hostDirs dir
        )) (name: mkHost (dir + "/${name}"));
}
