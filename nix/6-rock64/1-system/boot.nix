# Boot ###############################################################################################################################################
#
# Console output for a headless board: the serial console on ttyS2, with HDMI as /dev/console.
#

{ lib, ... }:
{
    config = lib.mkMerge [

        # Console Output #############################################################################################################################
        {
            boot.kernelParams = [
                "console=ttyS2,115200n8"
                "console=tty0" # Last console listed becomes /dev/console, so userspace output lands on HDMI
            ];
        }
    ];
}
