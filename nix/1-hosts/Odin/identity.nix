# Odin identity: what other hosts know about it

{
    technet.host = {
        addresses = {
            lan = "192.168.0.3";
            wireguard = "10.100.100.2";
        };
        wireguard.publicKey = "WlTdwgmdSvXTGjB+kaOkZEV9vyOk/fKELv3IkRdJOAE=";
        dns.subdomains = [
            "activitywatch"
            "syncthing"
            "trilium"
        ];
        ssh = {
            hostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINnDCoaEbXWh0rJshd2alkRQrGo+jsmKssXXMVbivl4p";
            initrdHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICRPO+0Y6QP2ifSA5uMXaIn+aIzUnQFdShRp7QdeSNhg";
            aliases = true;
        };
        syncthing = {
            id = "CSIQ7OW-6MP3FSB-OBDABEA-S53TWYT-N2EFGT6-4FMUV7R-HMXLOF5-GLIW7AD";
            folders = [
                "ActivityWatch"
                "Documents"
                "Downloads"
                "eBooks"
                "Frigate"
                "Music"
                "Pictures"
                "Projects"
                "Sounds"
                "Torrents"
                "Videos"
            ];
        };
        borg.publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDhnn5URZ/2Dx4yFz4E2vfKhQGViGSDRgSixehg+wUXj odin-borg-repo-borgmatic";
        xBackups = {
            agentKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGKAWTL9Mk0V/yOKzGfN7Pdpxkk+hMMaCzTTH6cF1VUl x-backups-agent-odin";
            settings = {
                # All of /Storage, which Vorta used to back up.
                source_paths = [ "/Storage" ];
                canary_path = "/Storage/Apps/.vigil-canary";
                keep_hourly = 24;
                keep_daily = 7;
                keep_weekly = 4;
                keep_monthly = 12;
                keep_yearly = 3;
                skip_while_active = [ "gamemode-quiet.service" ];
            };
            repositories = {
                on-disk = {
                    repo = "/Storage/Files/Backups/Odin";
                    schedule = {
                        weekday = "sun";
                        day = 2;
                        hour = 13;
                    };
                };
                heimdall = {
                    repo = "ssh://borg@heimdall.technet/Storage/Files/Backups/Odin";
                    schedule = {
                        weekday = "sun";
                        day = 3;
                        hour = 13;
                    };
                };
                ragnarok = {
                    repo = "ssh://borg@ragnarok.technet/Storage/Backups/Odin";
                    # The long-term copy keeps Vorta's longer history.
                    keep_daily = 30;
                    keep_weekly = 8;
                    keep_monthly = 24;
                    schedule = {
                        weekday = "sun";
                        day = 4;
                        hour = 13;
                    };
                };
            };
        };
    };
}
