# Magic SysRq ########################################################################################################################################

{ config, lib, ... }:
{
    options.technet.core.magicSysrq.enable = lib.mkEnableOption "every Magic SysRq function";

    config = lib.mkIf config.technet.core.magicSysrq.enable {
        boot.kernel.sysctl."kernel.sysrq" = 1;
    };
}
