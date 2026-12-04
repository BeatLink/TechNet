# socket-fan identity: an IoT device with no NixOS system

{
    technet.host = {
        addresses = {
            lan = "192.168.0.15";
            mac = "80:64:6f:9d:94:d7";
        };
        esphome.config = ./esphome.nix;
    };
}
