# Initrd Ethernet NIC drivers: Intel (e1000e) and Realtek (r8169) for remote initrd unlock over WireGuard

{ config, lib, ... }:
let
    cfg = config.technet.platforms.network;
in
{
    options.technet.platforms.network = {
        intelEthernet.enable = lib.mkEnableOption "Intel Ethernet (e1000e) driver in initrd";
        realtekEthernet.enable = lib.mkEnableOption "Realtek Ethernet (r8169) driver in initrd";
    };

    config.boot.initrd.availableKernelModules =
        lib.optional cfg.intelEthernet.enable "e1000e" ++ lib.optional cfg.realtekEthernet.enable "r8169";
}
