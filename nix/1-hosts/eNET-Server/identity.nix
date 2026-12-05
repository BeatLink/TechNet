# eNET-Server identity: the eNET server, a WireGuard peer configured on its own side, with no NixOS system

{
    technet.host = {
        addresses.wireguard = "10.100.100.52";
        wireguard.publicKey = "VGMPRz95JuRtQMTYV2ANAF7AuDZU/igJgZB8ZZSAUXI=";
    };
}
