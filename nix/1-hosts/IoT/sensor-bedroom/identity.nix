# sensor-bedroom identity: an IoT device with no NixOS system

{
    technet.host = {
        addresses = {
            lan = "192.168.0.18";
            mac = "80:64:6f:9b:cd:0e";
        };
        esphome.config = ./esphome.nix;
    };
}
