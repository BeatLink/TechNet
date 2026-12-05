# Intel CPU: KVM and microcode updates for an Intel processor

{ config, lib, ... }:
{
    options.technet.platforms.cpu.intel.enable = lib.mkEnableOption "the Intel CPU platform";

    config = lib.mkIf config.technet.platforms.cpu.intel.enable {
        boot.kernelModules = [ "kvm-intel" ];
        hardware.cpu.intel.updateMicrocode = true;
    };
}
