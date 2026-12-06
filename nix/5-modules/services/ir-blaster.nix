# IR Blaster #########################################################################################################################################
#
# ir-blaster sends infrared from a CH340 board and ir-learn records codes through a USB sound card; both come from IR-Experiments. They answer
# over WireGuard only, and the codes live on the data drive because learned codes cannot be rebuilt.
#

{ config, lib, ... }:
let
    cfg = config.technet.services.irBlaster;
in
{
    options.technet.services.irBlaster = {
        enable = lib.mkEnableOption "the infrared blaster and code learner behind nginx";

        device = lib.mkOption {
            type = lib.types.str;
            example = "/dev/serial/by-id/usb-1a86_USB_Serial-if00-port0";
            description = "Serial device of the USB-UART driving the emitter.";
        };
    };

    config = lib.mkIf cfg.enable {
        users.users."ir-blaster".uid = 948;
        users.groups."ir-blaster".gid = 948;
        services.ir-blaster = {
            enable = true;
            inherit (cfg) device;
            dataDir = "/Storage/Services/IR-Blaster";
        };

        services.ir-learn.enable = true;

        technet.filesystems.storage.dependents = [ "ir-blaster" ];

        technet.services.nginx.vhosts = {
            ir-blaster = {
                inherit (config.services.ir-blaster) port;
                forceSSL = true;
                proxyHeaders = false;
            };
            ir-learn = {
                inherit (config.services.ir-learn) port;
                forceSSL = true;
                proxyHeaders = false;
            };
        };
    };
}
