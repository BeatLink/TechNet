# AMD CPU: KVM and microcode updates for an AMD processor

{ config, lib, ... }:
{
    options.technet.platforms.cpu.amd.enable = lib.mkEnableOption "the AMD CPU platform";

    config = lib.mkIf config.technet.platforms.cpu.amd.enable {
        boot.kernelModules = [ "kvm-amd" ];
        hardware.cpu.amd.updateMicrocode = true;
    };
}
