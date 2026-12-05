# Shader Cache #######################################################################################################################################
#
# Persists the GPU shader caches across the impermanence rollback so shaders are not recompiled at every boot. Mesa's is kept on every host; NVIDIA's
# only where the NVIDIA driver is loaded, read from the driver list rather than a flag so a host's graphics setup decides it.
#

{ config, lib, ... }:
let
    nvidia = builtins.elem "nvidia" config.services.xserver.videoDrivers;
in
{
    options.technet.desktop.shaderCache.enable =
        lib.mkEnableOption "keeping the GPU shader caches across the rollback";

    config =
        lib.mkIf (config.technet.desktop.shaderCache.enable && config.technet.users.beatlink.enable)
            {
                home-manager.users.beatlink.home.persistence."/Storage/Apps/System/ShaderCache".directories = [
                    ".cache/mesa_shader_cache"
                ]
                ++ lib.optionals nvidia [
                    ".cache/nvidia"
                    ".nv/ComputeCache"
                ];
            };
}
