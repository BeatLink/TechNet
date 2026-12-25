# Host Identity ######################################################################################################################################
#
# What other hosts and services need to know about this one: its addresses, WireGuard key, SSH host keys, Syncthing peering, borg and waypipe
# keys and X-Backups setup. Each host sets these in nix/1-hosts/<Name>/identity.nix; modules read every host's through the technetHosts module
# argument, built by nix/6-lib.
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
        addresses = {
            lan = optionalString;
            wireguard = optionalString;
            mac = optionalString;
        };

        wireguard = {
            publicKey = optionalString;
            server = lib.mkEnableOption "this host as the WireGuard hub every other peer dials in to";
            isolated = lib.mkEnableOption "answering only on the tunnel: the hub drops every connection this peer opens to it or to another peer";
            keepalive = mkOption {
                type = types.bool;
                default = true;
                description = "Whether the hub sends this peer keepalives, which a peer behind NAT needs to stay reachable.";
            };
        };

        dns.subdomains = mkOption {
            type = types.listOf types.str;
            default = [ ];
            description = "Services this host serves itself, each named <service>.<host>.technet by a CNAME to <host>.technet.";
        };

        ssh = {
            hostKey = optionalString;
            initrdHostKey = optionalString;
            aliases = lib.mkEnableOption "`<host>` and `<host>-boot` SSH aliases on every host, pointing at the WireGuard address";
        };

        syncthing = {
            id = optionalString;
            folders = mkOption {
                type = types.listOf types.str;
                default = [ ];
                description = "Syncthing folders this host shares with the mesh; each folder's peers are the hosts that list it.";
            };
        };

        borg.publicKey = optionalString;

        waypipe.publicKey = optionalString;

        esphome.config = mkOption {
            type = types.nullOr types.path;
            default = null;
            description = "This device's ESPHome config: a .nix file of the config attrset, or a function of { lib, pkgs } returning it.";
        };

        xBackups = {
            agentKey = optionalString;

            settings = mkOption {
                type = types.attrs;
                default = { };
                description = "X-Backups settings shared by this host's repositories: sources, canary and retention.";
            };

            repositories = mkOption {
                type = types.attrsOf types.attrs;
                default = { };
                description = "X-Backups repositories, named <host>-<name>: `repo`, a `schedule` of { weekday, day, hour }, and overrides.";
            };
        };
    };
}
