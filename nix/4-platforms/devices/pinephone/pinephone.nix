# Pine64 PinePhone (1.2) #############################################################################################################################
#
# Base PinePhone 1.2 hardware platform: Allwinner A64 device tree, megi's kernel, firmware, camera rear-flash permissions, MPU6050 accelerometer
# mount matrix, and pinephone-charge (chargectl).
#

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.platforms.devices.pinephone;

    flashAccess = pkgs.writeShellScript "camera-flash-access" ''
        for attr in flash_strobe flash_timeout; do
            [ -e "$1/$attr" ] || continue
            ${pkgs.coreutils}/bin/chgrp video "$1/$attr"
            ${pkgs.coreutils}/bin/chmod g+w "$1/$attr"
        done
    '';
in
{
    imports = [ inputs.pinephone-charge.nixosModules.default ];

    options.technet.platforms.devices.pinephone.enable =
        lib.mkEnableOption "the Pine64 PinePhone (1.2) hardware platform";

    config = lib.mkIf cfg.enable {
        # Kernel & Boot ------------------------------------------------------------------------------------------------------------------------------
        # megi's tree from https://github.com/BeatLink/PinePhoneKernel (AXP803 3k NTC charging, ANX7688, RTL8723CS, IP5xxx, PinePhone DTBs).
        # Substituted from Heimdall's Attic binary cache (nix/5-modules/services/attic.nix).
        boot = {
            kernelPackages = pkgs.linuxPackagesFor inputs.pinephone-kernel.packages.aarch64-linux.linux-pinephone-megi;
            kernelParams = [
                "console=tty0"
                "console=ttyS0,115200"
            ];
            kernelModules = [ ];
            initrd = {
                # Both false because megi's kernel builds neither set; true fails the build with modprobe: FATAL
                includeDefaultModules = false;
                systemd.tpm2.enable = false;
            };
        };

        # Firmware, Device Tree & Sensors ------------------------------------------------------------------------------------------------------------
        hardware = {
            firmware = [ (pkgs.callPackage "${inputs.mobile-nixos}/devices/pine64-pinephone/firmware" { }) ];
            deviceTree.name = "allwinner/sun50i-a64-pinephone-1.2.dtb";
            sensor.iio.enable = true;
        };

        # Camera flash access (libmegapixels) & MPU6050 accelerometer orientation --------------------------------------------------------------------
        services.udev = {
            extraRules = ''
                SUBSYSTEM=="leds", KERNEL=="white:flash", ACTION=="add", RUN+="${flashAccess} /sys%p"
            '';
            extraHwdb = ''
                sensor:modalias:of:NaccelerometerT_null_Cinvensense,mpu6050:*
                 ACCEL_MOUNT_MATRIX=0, 1, 0; -1, 0, 0; 0, 0, 1
            '';
        };

        # Charging -----------------------------------------------------------------------------------------------------------------------------------
        services.chargectl = {
            enable = true;
            profile = "maintain";
            group = "beatlink";
            band = {
                low = 75;
                high = 80;
            };
        };

        environment.persistence."/persistent".directories = [ "/var/lib/chargectl" ];
    };
}
