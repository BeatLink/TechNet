# socket-ragnarok identity: an IoT device with no NixOS system

{
    technet.host = {
        addresses = {
            wireguard = "10.100.100.18";
        };
        wireguard.publicKey = "oKg4d4atr/kVlXgfoKWqNPE/mGMo+uRhjJE4wPSUF2Q=";
        esphome.config = ./esphome.nix;
    };
}
