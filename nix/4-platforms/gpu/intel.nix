# Intel GPU: graphics drivers, hardware video acceleration, OpenCL compute, and diagnostics

{
    config,
    lib,
    pkgs,
    ...
}:
{
    options.technet.platforms.gpu.intel.enable = lib.mkEnableOption "the Intel GPU platform";

    config = lib.mkIf config.technet.platforms.gpu.intel.enable {
        hardware = {
            intel-gpu-tools.enable = true;
            graphics = {
                enable = true;
                extraPackages = [
                    # VA-API decode
                    pkgs.intel-media-driver
                    pkgs.intel-vaapi-driver
                    # Compute
                    pkgs.intel-compute-runtime-legacy1
                    # VDPAU
                    pkgs.libvdpau-va-gl
                ];
            };
        };
    };
}
