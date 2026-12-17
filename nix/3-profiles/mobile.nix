# Mobile profile: Linux smartphone defaults (mobile shell, native phone apps, waypipe client, NetworkManager, and fleet agents)

{
    config,
    lib,
    pkgs,
    ...
}:
{
    options.technet.profiles.mobile.enable = lib.mkEnableOption "the Linux mobile phone profile";

    config = lib.mkIf config.technet.profiles.mobile.enable {
        environment.systemPackages = [
            pkgs.wl-clipboard # Command line clipboard access for the session, which windowless programs shell out to
        ];

        technet = {
            profiles.desktop.enable = lib.mkDefault true;

            boot.systemdBoot.enable = lib.mkDefault true;
            # Outranks standard's mkDefault true while still letting a host override it.
            hardware.smartd.enable = lib.mkOverride 900 false; # eMMC and SD cards expose no SMART

            networking = {
                networkManager.enable = lib.mkDefault true;
                wireguard.networkManager.enable = lib.mkDefault true;
            };

            media.codecs.enable = lib.mkDefault true;
            phone.enable = lib.mkDefault true;

            apps = {
                waypipeApps.enable = lib.mkDefault true;
                core.xControl.enable = lib.mkDefault true;
                mobile = {
                    camera.enable = lib.mkDefault true;
                    phone.enable = lib.mkDefault true;
                    sms.enable = lib.mkDefault true;
                    xBooks.enable = lib.mkDefault true;
                    xBudget.enable = lib.mkDefault true;
                    xFitness.enable = lib.mkDefault true;
                    xGames.enable = lib.mkDefault true;
                    xMediaTracker.enable = lib.mkDefault true;
                    xTasks.enable = lib.mkDefault true;
                };
            };

            services = {
                waypipe.client.enable = lib.mkDefault true;
                xNix.agent.enable = lib.mkDefault true;
                xMonitor.agent.enable = lib.mkDefault true;
            };
        };
    };
}
