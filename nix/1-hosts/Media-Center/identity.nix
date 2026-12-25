# Media Center identity: a standalone machine with its own private repository, on the tunnel for support only

{
    technet.host = {
        addresses.wireguard = "10.100.100.8";
        wireguard.isolated = true; # Its key sits on an unencrypted disk
        ssh.aliases = true;
    };
}
