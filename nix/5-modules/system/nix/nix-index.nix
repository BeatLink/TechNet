# Nix Index ##########################################################################################################################################
#
# Answers a missing command by offering to run the package that provides it, from the prebuilt nix-index database the flake input ships. NixOS's own
# command-not-found is off because it reads the channel's programs.sqlite, which a flake-only system never populates, making every miss an error.
#

{ config, lib, ... }:
{
    options.technet.system.nix.nixIndex.enable =
        lib.mkEnableOption "nix-index's command-not-found handler in place of the channel one";

    config = lib.mkIf config.technet.system.nix.nixIndex.enable {
        programs = {
            nix-index.enable = true;
            command-not-found.enable = false;
        };

        environment.sessionVariables = {
            NIX_AUTO_RUN = "true";
            NIX_AUTO_RUN_INTERACTIVE = "true";
        };
    };
}
