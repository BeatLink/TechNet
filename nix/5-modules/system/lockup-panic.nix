# Lockup Panic #######################################################################################################################################
#
# Turns kernel soft and hard lockups into a panic, which the panic reboot then recovers from, and decides what a hung task does.
#

{ config, lib, ... }:
let
    cfg = config.technet.system.lockupPanic;
in
{
    options.technet.system.lockupPanic = {
        enable = lib.mkEnableOption "panicking on soft and hard lockups";

        hungTask = lib.mkOption {
            type = lib.types.enum [
                "log"
                "panic"
            ];
            default = "panic";
            description = ''
                `panic`: a task stuck past the kernel's default 120 s panics.

                `log`: a task stuck 20 s is reported with every CPU's backtrace
                and left running, for a host whose watchdog does the reset and
                should find that stack already in the log.
            '';
        };
    };

    config = lib.mkIf cfg.enable {
        boot.kernel.sysctl = {
            "kernel.softlockup_panic" = 1;
            "kernel.hardlockup_panic" = 1;
        }
        // (
            if cfg.hungTask == "panic" then
                { "kernel.hung_task_panic" = 1; }
            else
                {
                    "kernel.hung_task_timeout_secs" = 20;
                    "kernel.hung_task_all_cpu_backtrace" = 1;
                    "kernel.hung_task_panic" = 0;
                }
        );
    };
}
