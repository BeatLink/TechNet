# light-bedroom identity: an IoT device with no NixOS system

{
    technet.host = {
        addresses = {
            lan = "192.168.0.8";
            mac = "8c:ce:4e:4d:6e:44";
        };
        esphome.config = ./esphome.nix;
    };
}
