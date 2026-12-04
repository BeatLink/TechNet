# Host Identity ######################################################################################################################################
#
# What other hosts need to know about this one: its addresses and SSH host keys. Each host sets these in nix/hosts/<Name>; modules read them from
# every host through inputs.self.nixosConfigurations.
#

{ lib, ... }:
let
    inherit (lib) mkOption types;
    optionalString = mkOption {
        type = types.nullOr types.str;
        default = null;
    };
in
{
    options.technet.host = {
        lanAddress = optionalString;
        wireguardAddress = optionalString;
        sshHostKey = optionalString;
        sshInitrdHostKey = optionalString;
        sshAliases = lib.mkEnableOption "`<host>` and `<host>-boot` SSH aliases on every host, pointing at the WireGuard address";
    };
}
