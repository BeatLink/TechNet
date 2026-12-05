# X-Music ############################################################################################################################################
#
# The X-Music web app and sync server: the music library the desktop app on Odin syncs here, played in a browser or the phone app from this server's
# own copy of /Storage/Files/Music, which it scans and streams. Its admins are the accounts file in secrets/2-server/x-music.yaml, beside the admin's
# generated password; browsers and devices sign in as them. The music folder is added once under Folders, signed in as the admin.
#
{
    config,
    inputs,
    pkgs,
    ...
}:
{
    imports = [ inputs.x-music.nixosModules.default ];

    sops.secrets.x_music_password_hash.sopsFile = "${config.technet.security.sops.path}/x-music.yaml";

    services.x-music = {
        enable = true;
        port = 9007;
        adminsFile = config.sops.secrets.x_music_password_hash.path;
        # Where paired devices reach this server's sync, through nginx below.
        syncAddress = "https://music.heimdall.technet/api/";
    };

    environment.persistence."/Storage/Services/X-Music".directories = [
        "/var/lib/private/x-music"
    ];

    systemd.services.x-music.serviceConfig = {
        # Impermanence leaves the persisted copy world-readable, exposing the library and play history to every local account
        ExecStartPre = [
            "+${pkgs.coreutils}/bin/chmod 0700 /Storage/Services/X-Music"
        ];
        # The music is world-readable (directories.nix), so the service's dynamic user reads it; it never writes there.
        ReadOnlyPaths = [ "/Storage/Files/Music" ];
    };

    technet.services.nginx.vhosts.x-music = {
        domain = "music.heimdall.technet";
        port = 9007;
        extraConfig = {
            # A device's first sync can pass nginx's 10M default, and a song streams through for as long as it plays, so nothing is buffered
            # and a paused <audio> element may leave the connection quiet past the 60s default.
            extraConfig = ''
                client_max_body_size 256m;
                proxy_buffering off;
                proxy_read_timeout 1h;
            '';
        };
    };
}
