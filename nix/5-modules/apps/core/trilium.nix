# Trilium Desktop ####################################################################################################################################

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.core.trilium;

    # Its wrapper reads no NIXOS_OZONE_WL, so the flags that switch it off X11 are spelled out here.
    trilium-desktop = pkgs.symlinkJoin {
        name = "trilium-desktop";
        paths = [ pkgs.trilium-desktop ];
        nativeBuildInputs = [ pkgs.makeWrapper ];
        postBuild = ''
            wrapProgram $out/bin/trilium --add-flags "--ozone-platform-hint=auto --enable-features=WaylandWindowDecorations --enable-wayland-ime=true"
        '';
    };
in
{
    options.technet.apps.core.trilium.enable = lib.mkEnableOption "Trilium Notes desktop app";

    config = lib.mkIf cfg.enable {
        # Electron takes both the wm_class and the userData name from the asar's package.json, so a build handing it a loose main.cjs instead breaks the panel match and the persisted path at once
        technet.desktop.apps.trilium = {
            description = "Trilium Notes";
            command = "${trilium-desktop}/bin/trilium";
            desktopFile = "${trilium-desktop}/share/applications/Trilium.desktop";
            socket = "$HOME/.config/trilium-37840/SingletonSocket";
        };

        technet.services.nginx.vhosts.trilium = {
            port = 37840;
            forceSSL = true;
            proxyHeaders = false;
        };

        home-manager.users.beatlink.home = {
            packages = [ trilium-desktop ];
            persistence."/Storage/Apps/Core/Trilium".directories = [
                ".local/share/trilium-data"
                ".config/trilium-37840" # Electron userData; Trilium names it after its port, so TRILIUM_PORT changes this path
            ];
        };
    };
}
