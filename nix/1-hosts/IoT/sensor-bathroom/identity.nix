# sensor-bathroom identity: an IoT device with no NixOS system

{
    technet.host = {
        addresses = {
            lan = "192.168.0.17";
            mac = "80:64:6f:9b:d0:21";
        };
        esphome.config = ./esphome.nix;
    };
}
