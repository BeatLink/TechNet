# light-bathroom identity: an IoT device with no NixOS system

{
    technet.host = {
        addresses = {
            lan = "192.168.0.10";
            mac = "8c:ce:4e:4d:6d:9b";
        };
        esphome.config = ./esphome.nix;
    };
}
