# Calibre-Web-NextGen
#
# Used for eBook viewing and management.
#
# https://github.com/new-usemame/Calibre-Web-NextGen

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
{
    users.users."calibre-web".uid = 981;
    users.groups."calibre-web".gid = 977;
    users.groups.ebooks.gid = 972;
    users.users.beatlink.extraGroups = [ "ebooks" ];
    # X-Monitor's `calibre_web` plugin authenticates to /opds as this account to
    # confirm the DB layer actually serves a real book feed, not just that
    # the login page renders. Calibre-Web has no declarative user creation
    # (accounts live only in its own SQLite DB) — create an "x-monitor" user once
    # by hand under Admin > User Management with Guest/Download-only
    # permissions, then store its password here to match, the same
    # one-time-manual-step pattern as Traccar's x-monitor account (see
    # traccar.nix).
    sops.secrets.calibre_web_x_monitor_password = {
        sopsFile = "${config.technet.security.sops.path}/calibre-web.yaml";
        group = "x-monitor-credentials"; # Read by whichever X-Monitor transport runs the `cat` — the agent today, x-monitor-access as fallback
        mode = "0440";
    };

    services.calibre-web-nextgen = {
        enable = true;
        # nixpkgs' own calibre, which cache.nixos.org serves; any override of it is rebuilt here from source with its timing-sensitive tests
        package = inputs.calibre-web-nextgen.packages.${pkgs.stdenv.hostPlatform.system}.default.override {
            inherit (pkgs) calibre;
        };
        port = 8083;
        listenAddress = "127.0.0.1"; # Only nginx reaches it; exposed directly over WireGuard it holds half-open requests forever
        configDir = "/Storage/Services/Calibre-Web/config";
        libraryDir = "/Storage/Files/eBooks/Calibre/Library";
        ingestDir = "/Storage/Services/Calibre-Web/Uploads";
    };

    systemd.tmpfiles.settings."Calibre-Web" = {
        "/Storage/Services/Calibre-Web".d = {
            user = "calibre-web";
            group = "calibre-web";
            mode = "0750";
        };
        "/Storage/Services/Calibre-Web/Uploads".d = {
            user = "calibre-web";
            group = "calibre-web";
            mode = "0750";
        };
        "/Storage/Files/eBooks".d = {
            user = "beatlink";
            group = "ebooks";
            mode = "2775";
        };
        "/Storage/Files/eBooks/Calibre/Library".d = {
            user = "calibre-web";
            group = "ebooks";
            mode = "2775";
        };
    };

    # The library sits inside the Syncthing-managed eBooks folder, shared with Syncthing through the ebooks group (see syncthing.nix).
    users.users.calibre-web.extraGroups = [ "ebooks" ];
    # The web app and the ingest watcher both write into the shared library.
    systemd.services =
        lib.genAttrs
            [
                "calibre-web-nextgen"
                "calibre-web-nextgen-auto-zipper"
                "calibre-web-nextgen-checksums"
                "calibre-web-nextgen-ingest"
                "calibre-web-nextgen-metadata"
                "calibre-web-nextgen-preview-cache"
            ]
            (_: {
                serviceConfig.UMask = "0002";
            })
        // {
            # Runs as a boot service rather than an activation script, which runs in the initrd and would stall switch-root walking /Storage
            ebooks-shared-group = {
                description = "Fold eBooks back into the shared ebooks group";
                wantedBy = [ "multi-user.target" ];
                unitConfig.RequiresMountsFor = [ "/Storage/Files/eBooks" ];
                serviceConfig.Type = "oneshot";
                script = ''
                    ${pkgs.findutils}/bin/find /Storage/Files/eBooks \! -group ebooks \
                        -exec ${pkgs.coreutils}/bin/chgrp ebooks {} + 2>/dev/null || true
                    ${pkgs.findutils}/bin/find /Storage/Files/eBooks -type d \! -perm -g+rwxs \
                        -exec ${pkgs.coreutils}/bin/chmod g+rwxs {} + 2>/dev/null || true
                    ${pkgs.findutils}/bin/find /Storage/Files/eBooks -type f \! -perm -g+rw \
                        -exec ${pkgs.coreutils}/bin/chmod g+rw {} + 2>/dev/null || true
                '';
            };
        };

    technet.services.nginx.vhosts.calibre-web = {
        domain = "calibre-web.heimdall.technet";
        port = 8083;
    };
}
