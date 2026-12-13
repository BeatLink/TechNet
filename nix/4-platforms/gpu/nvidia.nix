# NVIDIA GPU: proprietary driver, dynamic boost, fine-grained power management, and CUDA cache placement

{
    config,
    lib,
    ...
}:
let
    cfg = config.technet.platforms.gpu.nvidia;
in
{
    options.technet.platforms.gpu.nvidia = {
        enable = lib.mkEnableOption "the NVIDIA GPU platform";

        user = lib.mkOption {
            type = lib.types.str;
            default = "beatlink";
            description = "User whose session places CUDA_CACHE_PATH under XDG cache.";
        };
    };

    config = lib.mkIf cfg.enable {
        services.xserver.videoDrivers = [ "nvidia" ]; # Keep explicit: nixos-hardware's gpu/amd and gpu/nvidia both mkDefault this, so dropping it merges "modesetting" back in, which claims the dGPU and kills the NVIDIA-G0 offload provider

        hardware.nvidia = {
            dynamicBoost.enable = true;
            powerManagement = {
                enable = true;
                finegrained = true;
            };
            package = config.boot.kernelPackages.nvidiaPackages.production.overrideAttrs (previous: {
                # Drop once nixpkgs gives nvidia_drv.so a runpath: without it Xorg cannot find libnvidia-allocator.so.1 and crashes on start.
                postInstall = toString (previous.postInstall or "") + ''
                    patchelf --set-rpath "$out/lib:$libPath" $bin/lib/xorg/modules/drivers/nvidia_drv.so
                '';
            });
        };

        systemd.services.nvidia-powerd.restartIfChanged = false; # A restart after a kernel bump fails against the old module and rolls the deploy back

        home-manager.users.${cfg.user} =
            { config, ... }:
            {
                home.sessionVariables.CUDA_CACHE_PATH = "${config.xdg.cacheHome}/nv";
            };
    };
}
