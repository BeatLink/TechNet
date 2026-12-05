# IR Blaster #########################################################################################################################################
# ir-blaster sends infrared from the CH340 board and ir-learn records codes through the USB sound card; both come from IR-Experiments.
# They answer over WireGuard only, and the codes live on the data drive because learned codes cannot be rebuilt.
#

{ inputs, ... }:
{
    imports = [ inputs.ir-experiments.nixosModules.default ];

    services.ir-blaster = {
        enable = true;
        device = "/dev/serial/by-id/usb-1a86_USB_Serial-if00-port0";
        dataDir = "/Storage/Services/IR-Blaster";
    };

    services.ir-learn.enable = true;

    technet.vhosts.ports = {
        ir-blaster = 9620;
        ir-learn = 9621;
    };
}
