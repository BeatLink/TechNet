# Pi-Hole Client #####################################################################################################################################
#
# Points this host's resolver at the TechNet's Pi-hole over WireGuard, with public resolvers behind it for when the tunnel is down.
#

{
    config,
    lib,
    inputs,
    technetHosts,
    ...
}:
let
    piHoleHosts = lib.attrNames (
        lib.filterAttrs (
            _: system: system.config.technet.services.piHole.enable
        ) inputs.self.nixosConfigurations
    );
    address = technetHosts.${lib.head piHoleHosts}.addresses.wireguard;
in
{
    options.technet.services.piHole.client.enable =
        lib.mkEnableOption "resolving through the TechNet's Pi-hole over WireGuard";

    config = lib.mkIf config.technet.services.piHole.client.enable {
        assertions = [
            {
                assertion = lib.length piHoleHosts == 1;
                message = "technet.services.piHole.client needs exactly one host with technet.services.piHole.enable.";
            }
        ];

        networking.nameservers = [
            address
            "8.8.8.8"
            "1.1.1.1"
        ];
        systemd.network.networks."01-wireguard".dns =
            lib.mkIf config.technet.networking.wireguard.networkd.enable
                [ address ];
    };
}
