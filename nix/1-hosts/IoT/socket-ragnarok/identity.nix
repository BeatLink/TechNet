# socket-ragnarok identity: an IoT device with no NixOS system

{
    technet.host = {
        addresses = {
            wireguard = "10.100.100.18";
        };
        esphome.config = ./esphome.nix;
    };
}
