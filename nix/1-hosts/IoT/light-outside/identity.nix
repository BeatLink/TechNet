# light-outside identity: an IoT device with no NixOS system

{
    technet.host = {
        addresses = {
            lan = "192.168.0.12";
            mac = "80:64:6f:9e:31:00";
        };
        esphome.config = ./esphome.nix;
    };
}
