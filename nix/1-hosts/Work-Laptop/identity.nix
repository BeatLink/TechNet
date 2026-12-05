# Work-Laptop identity: the work laptop, a WireGuard peer configured on its own side, with no NixOS system

{
    technet.host = {
        addresses.wireguard = "10.100.100.51";
        wireguard.publicKey = "1J9wofO7+gHgkNAOMl51K3WmMknle/2b0dGT8jVLdAo=";
    };
}
