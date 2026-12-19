# X-Control Desktop ##################################################################################################################################
#
# X-Control's desktop app, whose daemon pairs this machine with the phones and computers over KDE Connect and drives the session for them.
#

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.core.xControl;
    packages = inputs.x-control.packages.${pkgs.stdenv.hostPlatform.system};
    wpeNode = config.technet.profiles.mobile.enable;
    x-control = if wpeNode then packages.wpe-node else packages.desktop;
    # WPE-Node names its hand-off socket after a hash of the profile folder, where Electron puts one inside it
    socket =
        if wpeNode then
            "$XDG_RUNTIME_DIR/wpe-node/${
                builtins.substring 0 16 (builtins.hashString "sha256" "/home/beatlink/.config/x-control")
            }.sock"
        else
            "$HOME/.config/x-control/SingletonSocket";
in
{
    options.technet.apps.core.xControl.enable = lib.mkEnableOption "X-Control desktop app";

    config = lib.mkIf cfg.enable {
        networking.firewall = rec {
            allowedTCPPortRanges = [
                {
                    from = 1716;
                    to = 1764;
                }
            ];
            allowedUDPPortRanges = allowedTCPPortRanges;
        };

        technet.desktop = {
            displayWait.enable = true;
            apps.x-control = {
                description = "X-Control";
                command = "/run/current-system/sw/bin/x-control-desktop";
                args = [ "--hidden" ];
                desktopFile = "${x-control}/share/applications/x-control.desktop";
                inherit socket;
            };
        };

        # X-App's programs.x-control installs the app (WPE-Node on phones) set to sync on its port (23933) and opens it, with mDNS
        programs.x-control = {
            enable = true;
            package = x-control;
            openFirewall = true;
        };

        home-manager.users.beatlink.home = {
            persistence."/Storage/Apps/Core/X-Control".directories = [ ".config/x-control" ];
        };
    };
}
