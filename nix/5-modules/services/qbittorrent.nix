# qBittorrent ########################################################################################################################################
#
# Torrent management server with WebUI, Syncthing-friendly Downloading/Seeding layout, and optional Jackett search plugin integration.
#
# The Jackett search plugin (nova3/engines/jackett.py) lets qBittorrent's built-in Search tab query Jackett's indexers directly. With a custom
# --profile, qBittorrent scans <profileDir>/qBittorrent/data/nova3/engines for plugins — proven on Heimdall, where the stock plugins live there.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.services.qbittorrent;

    # Pinned to a commit (rather than tracking master) so the derivation
    # stays reproducible; bump commit + hash together to update the plugin.
    jackettPlugin = pkgs.fetchurl {
        url = "https://raw.githubusercontent.com/qbittorrent/search-plugins/62f296ed47010ab0ea9dbd43257a1a20025d1d1a/nova3/engines/jackett.py";
        hash = "sha256:17gd94bcr0b3lv7lvqnq00lw659izynpdx6rc7z71y5w3xwvpv84";
    };
in
{
    options.technet.services.qbittorrent = {
        enable = lib.mkEnableOption "qBittorrent torrent server";

        domain = lib.mkOption {
            type = lib.types.str;
            default = "qbittorrent.${lib.toLower config.networking.hostName}.technet";
            description = "HTTPS hostname for nginx.";
        };

        port = lib.mkOption {
            type = lib.types.port;
            default = 9050;
            description = "Loopback HTTP port for the qBittorrent WebUI.";
        };

        torrentingPort = lib.mkOption {
            type = lib.types.port;
            default = 6881;
            description = "TCP/UDP port for incoming BitTorrent connections.";
        };
    };

    config = lib.mkIf cfg.enable (
        lib.mkMerge [
            { technet.filesystems.storage.dependents = [ "qbittorrent" ]; }

            # qBittorrent ############################################################################################################################
            {
                # The WebUI password, as qBittorrent's own PBKDF2-HMAC-SHA512 digest
                # (@ByteArray(<b64 salt>:<b64 key>), 100k iterations) rather than plaintext.
                # It cannot go in serverConfig: the module renders that with
                # pkgs.writeText, so anything there is world-readable in the Nix store.
                sops.secrets.qbittorrent_webui_password_hash = {
                    sopsFile = "${config.technet.security.sops.path}/qbittorrent.yaml";
                    key = "webui_password_hash";
                    owner = "beatlink";
                    group = "beatlink";
                };

                services.qbittorrent = {
                    enable = true;
                    # Runs as beatlink so completed downloads land already owned by the
                    # account Syncthing runs as. Syncthing syncs permission bits on the
                    # 00-Inbox folder (ignorePerms = false), and chmod is owner-restricted,
                    # so a separate qbittorrent account would stall that folder no matter
                    # what group memberships were arranged.
                    user = "beatlink";
                    group = "beatlink";
                    profileDir = "/Storage/Services/Qbittorrent/profile";
                    webuiPort = cfg.port;
                    inherit (cfg) torrentingPort;
                    serverConfig.Preferences.WebUI = {
                        # Let requests originating on Heimdall itself skip the WebUI login,
                        # so X-Monitor's qbittorrent monitor can read the API over SSH from this
                        # host against 127.0.0.1 without a stored credential.
                        LocalHostAuth = false;

                        # Required for the above to be safe, and NOT optional here.
                        #
                        # nginx proxies the vhost with `proxyPass http://127.0.0.1:9050`, so
                        # every request forwarded from the network arrives at qBittorrent
                        # with a loopback peer address. Judged on the socket alone, those are
                        # indistinguishable from genuinely local ones — LocalHostAuth = false
                        # would then exempt the whole network from logging in.
                        #
                        # Turning this on makes qBittorrent trust the X-Forwarded-For header
                        # that `recommendedProxySettings` already sends, so it evaluates the
                        # ORIGINAL client address instead of nginx's. Proxied requests are
                        # then correctly seen as non-local and still authenticate; only
                        # processes on Heimdall itself are exempt, and those can read the
                        # profile's credentials off disk regardless.
                        ReverseProxySupportEnabled = true;
                        TrustedReverseProxiesList = "127.0.0.1";
                    };

                    # Matches the Downloading/Seeding split under /Storage/Files/00-Inbox/Torrents:
                    # in-progress torrents go to Downloading, and qBittorrent moves them to
                    # Seeding on completion. Keeping partials out of the completed directory
                    # matters here because Torrents is a sendreceive Syncthing folder --
                    # otherwise every partial file syncs out and then re-syncs repeatedly as
                    # it grows.
                    #
                    # Both key pairs are set because qBittorrent migrated Downloads\* to
                    # Session\* and reads whichever its config version calls for.
                    serverConfig.BitTorrent.Session = {
                        DefaultSavePath = "/Storage/Files/00-Inbox/Torrents/Seeding";
                        TempPath = "/Storage/Files/00-Inbox/Torrents/Downloading";
                        TempPathEnabled = true;
                    };
                    serverConfig.Preferences.Downloads = {
                        SavePath = "/Storage/Files/00-Inbox/Torrents/Seeding";
                        TempPath = "/Storage/Files/00-Inbox/Torrents/Downloading";
                        TempPathEnabled = true;
                    };
                };

                networking.firewall = {
                    allowedTCPPorts = [ cfg.torrentingPort ];
                    allowedUDPPorts = [ cfg.torrentingPort ];
                };

                technet.services.nginx.vhosts.qbittorrent = lib.mkIf config.technet.services.nginx.enable {
                    inherit (cfg) domain port;
                    authelia = config.technet.services.authelia.enable;
                };

                # Torrent data and profile state created while qbittorrent ran under its own
                # account are still owned by a uid that no longer has a name, which leaves
                # Syncthing unable to chmod them now that it syncs permission bits. Targeted
                # at those paths only, so nothing walks the rest of /Storage/Files.
                systemd.services.qbittorrent-chown-to-beatlink = {
                    description = "Hand leftover qbittorrent files to beatlink";
                    wantedBy = [ "qbittorrent.service" ];
                    before = [ "qbittorrent.service" ];
                    unitConfig.RequiresMountsFor = [ "/Storage" ];
                    serviceConfig.Type = "oneshot";
                    script = ''
                        for dir in /Storage/Files/00-Inbox/Torrents /Storage/Services/Qbittorrent; do
                            if [ -d "$dir" ]; then
                                ${pkgs.findutils}/bin/find "$dir" \! -user beatlink \
                                    -exec ${pkgs.coreutils}/bin/chown beatlink:beatlink {} + 2>/dev/null || true
                            fi
                        done
                    '';
                };

                systemd.tmpfiles.settings."Qbittorrent" = {
                    # Owned by beatlink so Syncthing, which owns this folder in the mesh, can write into it; tmpfiles would otherwise leave the parent root-owned
                    "/Storage/Files/00-Inbox/Torrents".d = {
                        user = "beatlink";
                        group = "beatlink";
                        mode = "0755";
                    };
                    # setgid keeps the group on anything created below these, matching both the service and Syncthing
                    "/Storage/Files/00-Inbox/Torrents/Seeding".d = {
                        user = "beatlink";
                        group = "beatlink";
                        mode = "2775";
                    };
                    "/Storage/Files/00-Inbox/Torrents/Downloading".d = {
                        user = "beatlink";
                        group = "beatlink";
                        mode = "2775";
                    };
                };

                systemd.services.qbittorrent = {
                    # nova3 search plugins are plain Python scripts; qBittorrent shells
                    # out to `python3` on PATH to run them (it does not bundle one).
                    path = [ pkgs.python3 ];

                    serviceConfig = {
                        Restart = "on-failure";

                        # Completed downloads land in /Storage/Files/00-Inbox/Torrents, a
                        # sendreceive Syncthing folder that now syncs permission bits.
                        # Keeping group write on new downloads means the modes qbittorrent
                        # creates already match what the setgid directories above imply, so
                        # Syncthing propagates them out rather than immediately chmod-ing
                        # every finished file to add the bit.
                        UMask = "0002";

                        LoadCredential = [
                            "webui_password_hash:${config.sops.secrets.qbittorrent_webui_password_hash.path}"
                        ];

                        # ExecStartPre lines are argv-split by systemd, not run through a
                        # shell, so $(), quoting, and > redirection need an explicit wrapper
                        # rather than a bare command string.
                        ExecStartPre = [
                            # Runs after the module's own ExecStartPre, which reinstalls
                            # qBittorrent.conf from the store on every start -- so without
                            # this the password key would be wiped each restart and
                            # qBittorrent would print a new temporary password to the
                            # journal. Appends the key if absent, replaces it if present.
                            (lib.getExe (
                                pkgs.writeShellApplication {
                                    name = "qbittorrent-set-webui-password";
                                    runtimeInputs = [
                                        pkgs.gawk
                                        pkgs.coreutils
                                    ];
                                    text = ''
                                        conf=/Storage/Services/Qbittorrent/profile/qBittorrent/config/qBittorrent.conf
                                        hash=$(cat "$CREDENTIALS_DIRECTORY/webui_password_hash")

                                        # Inserted directly under [Preferences] rather than
                                        # appended, so it lands in the right section even if a
                                        # later-sorting one is ever added to serverConfig. awk
                                        # rather than sed because the base64 hash contains / and
                                        # & , which sed's s/// would interpret.
                                        awk -v hash="$hash" '
                                            /^WebUI\\Password_PBKDF2=/ { next }
                                            { print }
                                            /^\[Preferences\]$/ { print "WebUI\\Password_PBKDF2=" hash }
                                        ' "$conf" > "$conf.new"
                                        mv -f "$conf.new" "$conf"
                                        chmod 600 "$conf"
                                    '';
                                }
                            ))
                        ];
                    };
                };
            }

            # Jackett Search Plugin ##################################################################################################################
            (lib.mkIf config.services.jackett.enable {
                sops.secrets.qbittorrent_jackett_api_key = {
                    sopsFile = "${config.technet.security.sops.path}/qbittorrent.yaml";
                    key = "jackett_api_key";
                    owner = "beatlink";
                    group = "beatlink";
                };

                systemd.services.qbittorrent.serviceConfig = {
                    LoadCredential = [
                        "jackett_api_key:${config.sops.secrets.qbittorrent_jackett_api_key.path}"
                    ];

                    # Installs the pinned Jackett plugin script and a jackett.json
                    # populated from the sops-managed API key. Runs as the service's
                    # own (unprivileged) user since the unit is otherwise hardened
                    # with ProtectHome/ProtectSystem, so the key path resolves through
                    # LoadCredential rather than being written into the Nix store.
                    ExecStartPre = [
                        (lib.getExe (
                            pkgs.writeShellApplication {
                                name = "qbittorrent-install-jackett-plugin";
                                runtimeInputs = [ pkgs.coreutils ];
                                text = ''
                                    install -Dm644 ${jackettPlugin} \
                                        /Storage/Services/Qbittorrent/profile/qBittorrent/data/nova3/engines/jackett.py
                                '';
                            }
                        ))
                        (lib.getExe (
                            pkgs.writeShellApplication {
                                name = "qbittorrent-render-jackett-config";
                                runtimeInputs = [ pkgs.jq ];
                                text = ''
                                    jq -n \
                                        --arg api_key "$(cat "$CREDENTIALS_DIRECTORY/jackett_api_key")" \
                                        --arg url "http://127.0.0.1:${toString config.services.jackett.port}" \
                                        '{api_key: $api_key, url: $url, tracker_first: false, thread_count: 20}' \
                                        > /Storage/Services/Qbittorrent/profile/qBittorrent/data/nova3/engines/jackett.json
                                '';
                            }
                        ))
                    ];
                };
            })
        ]
    );
}
