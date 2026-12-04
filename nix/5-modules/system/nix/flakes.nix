# Flakes #############################################################################################################################################
#
# Enables flakes, pins nixpkgs to the flake's own input, and keeps Nix's profile links under ~/.local/state. Also names the flake the fleet deploys
# from: Heimdall's X-Monitor builds and activates every host's closure from it, and each agent's sudo rules name it.
#

{
    config,
    inputs,
    lib,
    ...
}:
{
    options.technet.system.nix = {
        flakes.enable = lib.mkEnableOption "flakes with nixpkgs pinned to the flake's input";

        flake = lib.mkOption {
            type = lib.types.str;
            default = "github:BeatLink/TechNet";
            description = ''
                Flake reference every host is deployed from.

                Heimdall's X-Monitor deployment monitors evaluate
                `<flake>#nixosConfigurations.<host>` and switch each host to the
                result, so one value decides what the whole fleet runs. The agents'
                sudo rules are written against it too, which is why it is an option
                rather than a literal repeated in both places.

                The published flake rather than a local checkout: a host has no copy
                of the working tree, and a deploy has to be reproducible from what
                was pushed.
            '';
        };
    };

    config = lib.mkIf config.technet.system.nix.flakes.enable {
        nix = {
            settings.use-xdg-base-directories = true;
            extraOptions = ''
                experimental-features = nix-command flakes
            '';
            registry.nixpkgs.flake = inputs.nixpkgs;
            nixPath = [ "nixpkgs=${inputs.nixpkgs.outPath}" ]; # Configures nix to use nixpkgs from flakes, fixes pesky errors in nix-shell
        };
    };
}
