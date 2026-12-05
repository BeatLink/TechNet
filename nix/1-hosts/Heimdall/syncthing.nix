# Heimdall's Syncthing: where the data lives, the web UI, and the API key X-Monitor reads.

{ pkgs, ... }:
{
    technet.services.syncthing = {
        enable = true;
        folderOptions = {
            rescanIntervalS = 86400;
            fsWatcherEnabled = true;
            fsWatcherDelayS = 60;
        };
        # X-Monitor reads the key only at startup, so it is restarted once the extracted copy is fresh.
        apiKeyOnChange = "systemctl start syncthing-x-monitor-api-key.service && systemctl try-restart --no-block x-monitor.service";
    };

    sops.secrets.syncthing_api_key.restartUnits = [ "homepage-dashboard.service" ];

    services.syncthing = {
        databaseDir = "/Storage/Services/Syncthing/Database";
        dataDir = "/Storage/Services/Syncthing/Data";
        configDir = "/Storage/Services/Syncthing/Config";
        settings = {
            options = {
                maxConcurrentIncomingRequestKiB = 32768;
                progressUpdateIntervalS = 30;
            };
            gui.insecureSkipHostcheck = true;
        };
    };

    systemd.services.syncthing.serviceConfig = {
        UMask = "0002"; # Files it pulls into eBooks must stay writable by the other ebooks-group services (see 1-system/directories.nix); this applies to every folder it writes
    };

    technet.services.nginx.vhosts.syncthing = {
        domain = "syncthing.heimdall.technet";
        port = 8384;
    };

    systemd.services.syncthing-x-monitor-api-key = {
        description = "Extract Syncthing's API key for X-Monitor";
        after = [ "syncthing-init.service" ];
        serviceConfig.Type = "oneshot";
        # Written beside Config rather than inside it, since Syncthing holds Config at 0700 and no group can reach a file there.
        script = ''
            ${pkgs.libxml2}/bin/xmllint --xpath 'string(configuration/gui/apikey)' \
                /Storage/Services/Syncthing/Config/config.xml \
                > /Storage/Services/Syncthing/.x-monitor-api-key.new
            chown root:x-monitor-credentials /Storage/Services/Syncthing/.x-monitor-api-key.new
            chmod 0440 /Storage/Services/Syncthing/.x-monitor-api-key.new
            mv -f /Storage/Services/Syncthing/.x-monitor-api-key.new \
                /Storage/Services/Syncthing/x-monitor-api-key
        '';
    };

    systemd.timers.syncthing-x-monitor-api-key = {
        wantedBy = [ "timers.target" ];
        timerConfig = {
            OnBootSec = "1m";
            OnUnitActiveSec = "1h";
        };
    };
}
