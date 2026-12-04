# ir-fan identity: an IoT device with no NixOS system

{
    technet.host = {
        addresses = {
            lan = "192.168.0.14";
            mac = "e0:98:06:f9:a8:91";
        };
        esphome.config = ./esphome.nix;
    };
}
