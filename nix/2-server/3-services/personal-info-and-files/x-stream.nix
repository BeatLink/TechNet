# X-Stream ###########################################################################################################################################
#
# The X-Stream web app and sync server: a private YouTube client whose subscriptions, playlists and watch history its devices sync here. It also
# sends a browser's YouTube requests on, since a browser's page cannot reach YouTube itself. Its admins are the accounts file in
# secrets/2-server/x-stream.yaml, beside the admin's generated password; browsers and devices sign in as them.
#
{
    config,
    inputs,
    pkgs,
    ...
}:
{
    imports = [ inputs.x-stream.nixosModules.default ];

    sops.secrets.x_stream_password_hash.sopsFile = "${config.technet.security.sops.path}/x-stream.yaml";

    services.x-stream = {
        enable = true;
        port = 9005;
        adminsFile = config.sops.secrets.x_stream_password_hash.path;
        # Where paired devices reach this server's sync, through nginx below.
        syncAddress = "https://stream.heimdall.technet/api/";
    };

    environment.persistence."/Storage/Services/X-Stream".directories = [
        "/var/lib/private/x-stream"
    ];

    # Impermanence leaves the persisted copy world-readable, exposing the watch history to every local account
    systemd.services.x-stream.serviceConfig.ExecStartPre = [
        "+${pkgs.coreutils}/bin/chmod 0700 /Storage/Services/X-Stream"
    ];

    technet.services.nginx.vhosts.x-stream = {
        domain = "stream.heimdall.technet";
        port = 9005;
        extraConfig = {
            # A device's first sync can pass nginx's 10M default, and a video's segments stream back through the server for a
            # browser, so nothing is buffered and a long segment may take past the 60s default.
            extraConfig = ''
                client_max_body_size 256m;
                proxy_buffering off;
                proxy_read_timeout 5m;
            '';
        };
    };
}
