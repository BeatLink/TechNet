# Heimdall identity: what other hosts know about it

{
    technet.host = {
        addresses = {
            lan = "192.168.0.2";
            wireguard = "10.100.100.1";
        };
        wireguard = {
            publicKey = "SLW2DFKk+Cf5K5KZl0OLYrEGyqTCqYHBKV2mTA3W2hQ=";
            server = true;
        };
        ssh = {
            hostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICBUbcOarWmNGo5LRtmpx8Tr7cW3nNO6UvfwMdv/qoMc";
            initrdHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJoZQ1rR5JCvRHw0PykObtYgoEIonLL/vaomPc3qscGF";
            aliases = true;
        };
        syncthing = {
            id = "Q6AIAK4-4PFLB3Z-73QF54Y-EKQ2LC5-5FSVFRZ-RBGWFDI-KZQI45E-JBXXTQY";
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
        borg.publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFdCCw57/UyY1YBTjif2/bMsVDSOVurJ946fKMsBOyoI heimdall-borg-key";
        xBackups = {
            agentKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKJxOrgb0apKSkjgHYctGQArLodx3hkQTS5NkO6hZdxY x-backups-agent-heimdall";
            settings = {
                source_paths = [
                    "/Storage/Services"
                    "/Storage/Apps"
                    "/Storage/PhoneApps"
                ];
                canary_path = "/Storage/Services/.vigil-canary";
                keep_hourly = 6;
                keep_daily = 7;
                keep_weekly = 4;
                keep_monthly = 3;
                keep_yearly = 1;
            };
            repositories = {
                on-disk = {
                    repo = "/Storage/Files/Backups/Heimdall";
                    schedule = {
                        weekday = "mon";
                        day = 8;
                        hour = 4;
                    };
                };
                ragnarok = {
                    repo = "ssh://borg@ragnarok.technet/Storage/Backups/Heimdall";
                    schedule = {
                        weekday = "tue";
                        day = 9;
                        hour = 4;
                    };
                };
            };
        };
    };
}
