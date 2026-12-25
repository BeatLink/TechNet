# Media Center identity: a standalone machine with its own private repository, on the tunnel for support only

{
    technet.host = {
        addresses.wireguard = "10.100.100.8";
        wireguard = {
            publicKey = "H1ZbrcQhHDsbS6ciW7I6dcd+E7QMtVdeU5Rn734F0Do=";
            isolated = true; # Its key sits on an unencrypted disk
        };
        ssh = {
            aliases = true;
            hostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDNsORrDdM3cghDTpX7Xd2RevWQtwa8uQ+nK0peQFvE3";
        };
    };
}
