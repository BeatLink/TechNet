# Serial Console #####################################################################################################################################
#
# A way in without a display or network: a USB serial adapter plugged into the host answers the boot password prompts in the initrd and carries a
# login prompt once booted. Nothing runs while no adapter is attached.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.system.serialConsole;
    initrdSystemd = config.boot.initrd.systemd.package;
in
{
    options.technet.system.serialConsole = {
        enable = lib.mkEnableOption "USB serial console for initrd unlock and getty login";

        port = lib.mkOption {
            type = lib.types.str;
            default = "ttyUSB0";
            description = "TTY device name of the USB serial adapter.";
        };

        baud = lib.mkOption {
            type = lib.types.int;
            default = 115200;
            description = "Baud rate for the serial console.";
        };
    };

    config = lib.mkIf cfg.enable {
        boot.initrd = {
            availableKernelModules = [
                "ch341"
                "cp210x"
                "ftdi_sio"
                "pl2303"
            ];

            systemd = {
                storePaths = [
                    "${pkgs.coreutils}/bin/stty"
                    "${initrdSystemd}/bin/systemd-tty-ask-password-agent"
                ];

                services.serial-unlock = {
                    description = "Answer boot password prompts on the USB serial adapter";
                    bindsTo = [ "dev-${cfg.port}.device" ];
                    after = [ "dev-${cfg.port}.device" ];
                    wantedBy = [ "dev-${cfg.port}.device" ];
                    before = [ "initrd-switch-root.target" ];
                    conflicts = [ "initrd-switch-root.target" ];
                    unitConfig.DefaultDependencies = "no";
                    serviceConfig = {
                        ExecStartPre = "${pkgs.coreutils}/bin/stty -F /dev/${cfg.port} ${toString cfg.baud}";
                        ExecStart = "${initrdSystemd}/bin/systemd-tty-ask-password-agent --watch --console=/dev/${cfg.port}";
                        Restart = "always";
                        RestartSec = 2;
                    };
                };
            };
        };

        services.udev.extraRules = ''
            SUBSYSTEM=="tty", KERNEL=="${cfg.port}", TAG+="systemd", ENV{SYSTEMD_WANTS}+="serial-getty@${cfg.port}.service"
        '';
    };
}
