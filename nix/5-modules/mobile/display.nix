args@{
    config,
    lib,
    pkgs,
    inputs,
    ...
}:
let
    mod =
        (
            { pkgs, lib, ... }:
            {
                # Xwayland #######################################################################################################################################

                programs.xwayland.enable = false;

                # Qt defaults to xcb, and there is no X server here.
                environment.sessionVariables.QT_QPA_PLATFORM = "wayland";

                # Compositor #####################################################################################################################################

                services = {
                    avahi.enable = false;
                };

                # Session ########################################################################################################################################

                # tty1 belongs to the shell.
                systemd.targets.getty.wants = lib.mkForce [ ];

                # Backlight ######################################################################################################################################

                # After systemd-backlight, which would otherwise land after this and undo it.
                systemd.services.backlight-max = {
                    description = "Set the panel backlight to maximum at boot";
                    wantedBy = [ "multi-user.target" ];
                    after = [ "systemd-backlight@backlight:backlight.service" ];
                    serviceConfig = {
                        Type = "oneshot";
                        RemainAfterExit = true;
                        ExecStart = pkgs.writeShellScript "backlight-max" ''
                            for panel in /sys/class/backlight/*; do
                                [ -e "$panel/max_brightness" ] || continue
                                cat "$panel/max_brightness" > "$panel/brightness"
                            done
                        '';
                    };
                };

                # Shell settings #################################################################################################################################

                # Exported to dconf/shell; edit on the phone, then nixtool run maintenance/export-dconf
                programs.dconf.profiles.user.databases = [
                    {
                        settings = {
                            "org/gnome/desktop/interface".show-battery-percentage = true;

                            # Anyone who picks the phone up can read a locked screen, so the lock screen shows no notifications at all.
                            "org/gnome/desktop/notifications".show-in-lock-screen = false;

                            # Scales a window that cannot shrink to the usable area down to fit it, instead of phoc sliding the excess under the top bar.
                            "sm/puri/phoc".scale-to-fit = true;

                            # phoc draws the focus frame at the unscaled size, so leaving it on paints a block of blue beside every scaled window.
                            "mobi/phosh/phoc".focus-frame = false;
                        };
                    }
                ];

                # Packages #######################################################################################################################################

                environment.systemPackages = with pkgs; [
                    gnome-terminal
                    pipes
                    hunspellDicts.en_US
                ];

                documentation.nixos.enable = false;
                environment.gnome.excludePackages = [ pkgs.gnome-tour ];

                environment.etc."machine-info".text = lib.mkDefault ''
                    CHASSIS="phone"
                '';
            }
        )
            args;
in
{
    config = lib.mkIf config.technet.phone.enable (mod.config or mod);
}
