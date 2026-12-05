# light-kitchen identity: an IoT device with no NixOS system

{
    technet.host = {
        addresses = {
            lan = "192.168.0.10";
            mac = "80:64:6f:9e:2d:91";
        };
        esphome.config = ./esphome.nix;
    };
}
