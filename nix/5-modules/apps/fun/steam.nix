# Steam ##############################################################################################################################################
#
# Steam, GameMode, and the gamescope compositor that games render inside.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.fun.steam;

    pausedUserUnits = [
        "syncthing.service"
        "syncthingtray.service"
        "variety.service"
        "linux-sidebar.service"
        "gallery-dl-blockurl-sync.timer"
    ];

    pausedSystemUnits = [
        "zfs-scrub.timer"
        "zpool-trim.timer"
        "fstrim.timer"
    ];

    # Plain autostart programs rather than units, so they are signalled by name and not brought back afterwards.
    killedApps = [
        "gmusicbrowser"
        "quodlibet"
    ];

    # Active for as long as a game runs, so X-Monitor's backups on this host skip instead of starting.
    quietMarker = "gamemode-quiet.service";

    systemctl = "${pkgs.systemd}/bin/systemctl";
    pkill = "${pkgs.procps}/bin/pkill";

    quietStart = pkgs.writeShellScript "gamemode-quiet-start" ''
        ${systemctl} --user stop ${lib.concatStringsSep " " pausedUserUnits} || true
        ${systemctl} stop ${lib.concatStringsSep " " pausedSystemUnits} || true
        ${systemctl} start ${quietMarker} || true
        ${lib.concatMapStringsSep "\n" (app: "${pkill} -f ${app} || true") killedApps}
    '';

    # A game that dies without gamemode running this hook leaves these stopped until the next boot starts them again.
    quietEnd = pkgs.writeShellScript "gamemode-quiet-end" ''
        ${systemctl} --user start ${lib.concatStringsSep " " pausedUserUnits} || true
        ${systemctl} start ${lib.concatStringsSep " " pausedSystemUnits} || true
        ${systemctl} stop ${quietMarker} || true
    '';
in
{
    options.technet.apps.fun.steam.enable =
        lib.mkEnableOption "Steam, gamescope, and GameMode with quiet-hours hooks";

    config = lib.mkIf cfg.enable (
        lib.mkMerge [
            {
                programs.steam = {
                    enable = true;
                    remotePlay.openFirewall = true;
                    dedicatedServer.openFirewall = true;
                    localNetworkGameTransfers.openFirewall = true;
                    gamescopeSession.enable = true;
                };
                environment.systemPackages = [ pkgs.protonup-qt ];
            }

            {
                programs.gamescope = {
                    enable = true;
                    capSysNice = true; # Lets gamescope renice itself, which is what keeps its own thread ahead of the game under load
                    enableWsi = false; # The FROG WSI bypass layer kills every Vulkan client at startup with "Failed to get Wayland objects", so games never reach their first frame
                    args = [
                        "-W"
                        "1920"
                        "-H"
                        "1080"
                        "-r"
                        "120"
                        "-f"
                    ];
                    env = {
                        __NV_PRIME_RENDER_OFFLOAD = "1";
                        __NV_PRIME_RENDER_OFFLOAD_PROVIDER = "NVIDIA-G0";
                        __GLX_VENDOR_LIBRARY_NAME = "nvidia";
                        __VK_LAYER_NV_optimus = "NVIDIA_only";
                        __EGL_VENDOR_LIBRARY_FILENAMES = "/run/opengl-driver/share/glvnd/egl_vendor.d/10_nvidia.json";
                    };
                };
            }

            {
                programs.gamemode = {
                    enable = true;
                    settings = {
                        general = {
                            renice = 10;
                            inhibit_screensaver = 1;
                            script_timeout = 30;
                        };
                        custom = {
                            start = "${quietStart}";
                            end = "${quietEnd}";
                        };
                    };
                };

                users.users.beatlink.extraGroups = [ "gamemode" ];

                nixpkgs.overlays = [
                    (final: prev: {
                        gamemode = prev.gamemode.overrideAttrs (old: {
                            postFixup = (old.postFixup or "") + ''
                                patchelf --add-rpath "$lib/lib" "$lib/lib/libgamemodeauto.so.0.0.0"
                            '';
                        });
                    })
                ];
            }

            {
                systemd.services.gamemode-quiet = {
                    description = "Marks that a game is running";
                    serviceConfig = {
                        Type = "oneshot";
                        RemainAfterExit = true;
                        ExecStart = "${pkgs.coreutils}/bin/true";
                    };
                };

                security.polkit.extraConfig = ''
                    polkit.addRule(function (action, subject) {
                        var paused = ${builtins.toJSON (pausedSystemUnits ++ [ quietMarker ])};
                        if (action.id == "org.freedesktop.systemd1.manage-units" &&
                            subject.user == "beatlink" &&
                            paused.indexOf(action.lookup("unit")) >= 0) {
                            return polkit.Result.YES;
                        }
                    });
                '';
            }

            {
                home-manager.users.beatlink.home.persistence."/Storage/Apps/Fun/Steam".directories = [
                    ".local/share/Steam"
                ];
            }
        ]
    );
}
