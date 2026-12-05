# Firewall ###########################################################################################################################################
#
# The packet filter, closed by default. Each interface or port that has to be open is opened by the module that creates or serves it -- the WireGuard
# setups trust their own tunnel, Heimdall opens the port its peers dial -- so a host never trusts an interface it does not have.
#

{ config, lib, ... }:
{
    options.technet.security.firewall.enable = lib.mkEnableOption "the packet filter";

    config = lib.mkIf config.technet.security.firewall.enable {
        networking.firewall.enable = true;
    };
}
