# Lenovo IdeaPad Gaming 3 15ACH6: kernel modules, ACPI toggles, backlight, i2c, and lid behavior

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.platforms.devices.ideapad15ach6;
in
{
    options.technet.platforms.devices.ideapad15ach6 = {
        enable = lib.mkEnableOption "the Lenovo IdeaPad 15ACH6 laptop platform";

        conservationMode = lib.mkOption {
            type = lib.types.enum [
                0
                1
            ];
            default = 0;
            description = "ACPI battery conservation mode: 1 caps charging near 60%, 0 charges fully.";
        };

        fnLock = lib.mkOption {
            type = lib.types.enum [
                0
                1
            ];
            default = 1;
            description = "ACPI Fn lock: 1 fires media actions without Fn held, 0 makes F-keys plain function keys.";
        };
    };

    config = lib.mkIf cfg.enable {
        boot = {
            initrd.availableKernelModules = [
                "xhci_pci"
                "usbhid"
                "mt7921e"
                "ideapad_laptop"
            ];
            kernelParams = [ "pcie_aspm=off" ];
            loader.efi.canTouchEfiVariables = true;
        };

        hardware = {
            cpu.amd.ryzen-smu.enable = true;
            i2c.enable = true;
        };

        services.logind.settings.Login = {
            HandleLidSwitch = "ignore"; # The greeter suspends on lid close even when docked, so ignoring only the docked case is not enough
            HandleLidSwitchDocked = "ignore";
        };

        systemd.services = {
            # Fan behavior on the 15ACH6 follows the Fn+Q platform profile; the EC exposes no fan curve and the legacy ideapad fan_mode attribute is a no-op.
            ideapad-toggles = {
                description = "Set ideapad ACPI firmware toggles";
                wantedBy = [ "multi-user.target" ];
                serviceConfig.Type = "oneshot";
                script = ''
                    echo ${toString cfg.conservationMode} > "/sys/bus/platform/devices/VPC2004:00/conservation_mode"
                    echo ${toString cfg.fnLock} > "/sys/bus/platform/devices/VPC2004:00/fn_lock"
                '';
            };

            set-brightness = {
                description = "Set default screen brightness";
                wantedBy = [ "multi-user.target" ];
                serviceConfig = {
                    Type = "oneshot";
                    ExecStart = "${pkgs.brightnessctl}/bin/brightnessctl set 100%";
                };
            };
        };
    };
}
