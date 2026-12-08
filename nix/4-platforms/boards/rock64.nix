# Pine64 Rock64: RK3328 SBC hardware support, initrd drivers, device-tree overlays, and console output

{ config, lib, ... }:
{
    options.technet.platforms.boards.rock64.enable =
        lib.mkEnableOption "the Pine64 Rock64 board platform";

    config = lib.mkIf config.technet.platforms.boards.rock64.enable {
        boot = {
            kernelParams = [
                "console=ttyS2,115200n8"
                "console=tty0" # Last console listed becomes /dev/console, so userspace output lands on HDMI
            ];

            # Loaded at the very start of boot so HDMI, Ethernet, and USB disks are ready when the unlock needs them
            initrd.kernelModules = [
                "phy_rockchip_inno_hdmi" # Must load before rockchipdrm or the HDMI probe defers and the screen stays blank
                "rockchipdrm"
                "stmmac"
                "stmmac_platform"
                "dwmac_rk"
                "uas"
                "usb_storage"
            ];

            # This RTC has no battery, so after a power cut it reads 2016 and RTC_HCTOSYS sets the clock backwards to it, which journald answers by
            # rotating the log it is writing. Keeping the driver out means nothing reads it; timesyncd's persisted clock file is the floor instead.
            blacklistedKernelModules = [ "rtc_rk808" ];
        };

        # Stop the controller parking on one SuperSpeed bulk pipe: with both drives behind the hub under load, the controller stops answering and
        # the kernel declares it dead, dropping every disk at once. Mainline carries the fix but leaves it to each board's device tree.
        hardware.deviceTree = {
            # Without the name, systemd-boot leaves the firmware's device tree in place and the overlay never reaches the kernel
            name = "rockchip/rk3328-rock64.dtb";
            overlays = [
                # The DesignWare timer's reset hangs the board until a power cycle, so the kernel never gets a device for it
                {
                    name = "no-hardware-watchdog";
                    dtsText = ''
                        /dts-v1/;
                        /plugin/;
                        / {
                            compatible = "pine64,rock64", "rockchip,rk3328";
                            fragment@0 {
                                target-path = "/watchdog@ff1a0000";
                                __overlay__ {
                                    status = "disabled";
                                };
                            };
                        };
                    '';
                }
                {
                    name = "usb3-no-park-mode";
                    dtsText = ''
                        /dts-v1/;
                        /plugin/;
                        / {
                            compatible = "pine64,rock64", "rockchip,rk3328";
                            fragment@0 {
                                target-path = "/usb@ff600000";
                                __overlay__ {
                                    snps,parkmode-disable-ss-quirk;
                                };
                            };
                        };
                    '';
                }
            ];
        };
    };
}
