# light-bedroom-desk identity: an IoT device with no NixOS system

{
    technet.host = {
        addresses = {
            lan = "192.168.0.12";
            mac = "8c:ce:4e:4d:6e:7f";
        };
        esphome.config = ./esphome.nix;
    };
}
