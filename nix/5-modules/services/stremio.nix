# Stremio ############################################################################################################################################
#
# A shared Stremio for the network: the streaming server that turns a torrent into a playable HTTP stream, and the web UI that drives it.
# Between them they stand in for the desktop app -- any browser on TechNet opens the UI and plays through Heimdall.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.services.stremio;

    # nixpkgs already fetches the unfree server.js blob for stremio-service, so taking it from there keeps this on the version it tested.
    server = pkgs.stremio-service.server;

    # The build below registers no service worker, but a browser that loaded an earlier build still has the old one, which precaches
    # index.html and answers a bare "/" from cache without ever asking nginx. Serving this in its place retires those registrations:
    # the browser re-fetches the worker on navigation, and this one unregisters itself and empties the caches. It has no fetch handler,
    # so it never serves anything in the meantime.
    serviceWorkerKillSwitch = pkgs.writeText "stremio-web-service-worker.js" ''
        self.addEventListener("install", function () {
            self.skipWaiting();
        });

        self.addEventListener("activate", function (event) {
            event.waitUntil(
                (async function () {
                    await self.registration.unregister();
                    for (const key of await caches.keys()) {
                        await caches.delete(key);
                    }
                })()
            );
        });
    '';

    # Built from source rather than taken from upstream's release zip, so the streaming server it defaults to is set here instead of
    # being whatever address the published bundle was compiled with, and no service worker is registered.
    web = pkgs.stdenv.mkDerivation (finalAttrs: {
        pname = "stremio-web";
        version = "5.0.0-beta.40";

        src = pkgs.fetchFromGitHub {
            owner = "Stremio";
            repo = "stremio-web";
            tag = "v${finalAttrs.version}";
            hash = "sha256-+L/YU8R0zAWmIQHU3P2BBHnB/wLrN2r+ue4B9zy6n0w=";
        };

        pnpmDeps = pkgs.fetchPnpmDeps {
            inherit (finalAttrs) pname version src;
            fetcherVersion = 4;
            hash = "sha256-X9J+fvodEg8f+XaEDr7E58HHU9DgBlzIqbObJw68iFg=";
        };

        nativeBuildInputs = [
            pkgs.nodejs
            pkgs.pnpm_11
            pkgs.pnpmConfigHook
        ];

        # The upstream build names its asset directory after the checked-out commit, which a source tarball has no way to look up. Both are
        # `--replace-fail`, so a version bump that reworks either one fails the build instead of quietly shipping a UI that points at
        # the viewer's own machine. SearchParamsHandler compares the incoming ?streamingServerUrl against this exact value and, when they
        # match, applies it silently; any other address puts a confirmation modal in front of the user on every new profile.
        postPatch = ''
            substituteInPlace webpack.config.js \
                --replace-fail "const COMMIT_HASH = execSync('git rev-parse HEAD').toString().trim();" \
                               "const COMMIT_HASH = '${finalAttrs.version}';"

            substituteInPlace src/common/CONSTANTS.js \
                --replace-fail "const DEFAULT_STREAMING_SERVER_URL = 'http://127.0.0.1:11470/';" \
                               "const DEFAULT_STREAMING_SERVER_URL = 'https://${cfg.serverDomain}/';"
        '';

        # Read by useServiceWorkerUpdater, which returns before registering anything. Workbox still emits service-worker.js into the build,
        # but nothing asks the browser to install it, which leaves nginx the only thing deciding what a page request returns.
        env.SERVICE_WORKER_DISABLED = "true";

        buildPhase = ''
            runHook preBuild
            pnpm build
            runHook postBuild
        '';

        installPhase = ''
            runHook preInstall
            mkdir -p $out
            cp -r build/. $out/
            runHook postInstall
        '';

        meta = {
            description = "Browser build of Stremio, the media centre front end";
            homepage = "https://www.stremio.com/";
            license = lib.licenses.gpl3Only;
            platforms = lib.platforms.all;
        };
    });
in
{
    options.technet.services.stremio = {
        enable = lib.mkEnableOption "Stremio streaming server and web UI";

        domain = lib.mkOption {
            type = lib.types.str;
            default = "stremio.${lib.toLower config.networking.hostName}.technet";
            description = "HTTPS hostname for the Stremio web UI.";
        };

        serverDomain = lib.mkOption {
            type = lib.types.str;
            default = "stremio-server.${lib.toLower config.networking.hostName}.technet";
            description = "HTTPS hostname for the Stremio streaming server.";
        };

        serverPort = lib.mkOption {
            type = lib.types.port;
            # server.js hardcodes this and steps up to 11474 if it is taken; PORT is read only by the addon SDK and does not move this listener.
            default = 11470;
            description = "Loopback HTTP port for the Stremio streaming server.";
        };
    };

    config = lib.mkIf cfg.enable (
        lib.mkMerge [

            # Streaming Server #######################################################################################################################
            {
                systemd.services.stremio-server = {
                    description = "Stremio streaming server";
                    wantedBy = [ "multi-user.target" ];
                    wants = [ "network-online.target" ];
                    after = [ "network-online.target" ];

                    environment = {
                        APP_PATH = "/var/lib/stremio-server";
                        FFMPEG_BIN = lib.getExe' pkgs.jellyfin-ffmpeg "ffmpeg";
                        FFPROBE_BIN = lib.getExe' pkgs.jellyfin-ffmpeg "ffprobe";
                        # Without this the server sends CORS headers only to strem.io origins, and the UI below is served from neither
                        NO_CORS = "1";
                        # nginx owns TLS here; left on, the server opens 12470 and fetches a certificate for it from api.strem.io
                        NO_HTTPS_SERVER = "1";
                        # Nothing casts from a headless box, and leaving it on has the server scan the network for receivers
                        CASTING_DISABLED = "1";
                    };

                    # It shells out to `ps` while probing hardware transcoding at startup, and dies on the spawn if it is missing
                    path = [ pkgs.procps ];

                    serviceConfig = {
                        ExecStart = "${lib.getExe pkgs.nodejs} ${server}";
                        DynamicUser = true;
                        StateDirectory = "stremio-server";
                        Restart = "on-failure";
                    };
                };

                environment.persistence."/Storage/Services/Stremio-Server".directories = [
                    "/var/lib/private/stremio-server"
                ];

                systemd.tmpfiles.settings."Stremio-Server" = {
                    "/Storage/Services/Stremio-Server".d = {
                        user = "root";
                        group = "root";
                        mode = "0755";
                    };
                    "/Storage/Services/Stremio-Server/.nobackup".f = {
                        user = "root";
                        group = "root";
                        mode = "0644";
                    };
                };
            }

            # Reverse Proxy ##########################################################################################################################
            (lib.mkIf config.technet.services.nginx.enable {
                # Two names rather than one: the UI resolves every server call against the root of the streaming server URL, so putting the
                # server under a path on the UI's own name would drop the path and 404.
                technet.services.nginx.vhosts.stremio = {
                    inherit (cfg) domain;
                    port = cfg.serverPort; # Unused -- this vhost serves files, and the option is mandatory
                    extraConfig = {
                        root = "${web}";
                        locations = {
                            # The address above is only the UI's own default; the profile the wasm core starts from still carries
                            # 127.0.0.1:11470, the viewer's own machine, so an unaimed visit reports the server as unavailable. Handing the
                            # UI the URL it already calls its default makes it adopt it silently rather than through a modal, and the guard
                            # keeps the redirect from looping.
                            "= /" = {
                                index = "index.html";
                                tryFiles = "$uri $uri/ /index.html";
                                extraConfig = ''
                                    if ($arg_streamingServerUrl = "") {
                                        return 307 https://${cfg.domain}/?streamingServerUrl=https%3A%2F%2F${cfg.serverDomain}%2F;
                                    }
                                '';
                            };

                            "= /service-worker.js" = {
                                alias = "${serviceWorkerKillSwitch}";
                                # merge keeps the HSTS header nginx.nix sets for the whole http block, which this add_header would otherwise drop
                                extraConfig = ''
                                    add_header Cache-Control "no-store";
                                    add_header_inherit merge;
                                '';
                            };

                            # The UI is a single-page app, so an unknown path has to come back as index.html
                            "/" = {
                                index = "index.html";
                                tryFiles = "$uri $uri/ /index.html";
                            };
                        };
                    };
                };

                technet.services.nginx.vhosts.stremio-server = {
                    domain = cfg.serverDomain;
                    port = cfg.serverPort;
                    extraConfig.locations = {
                        # server.js reads the protocol off its own socket, so its redirect here hands the browser an http:// URL that the
                        # HTTPS UI refuses as mixed content; send people to the UI already pointed at this server instead
                        "= /".return = "307 https://${cfg.domain}/?streamingServerUrl=https%3A%2F%2F${cfg.serverDomain}%2F";

                        "/" = {
                            proxyPass = "http://127.0.0.1:${toString cfg.serverPort}";
                            proxyWebsockets = true;
                            recommendedProxySettings = true;
                            # Video is streamed rather than served as a page: buffering it stalls playback, and a paused player idles the
                            # connection well past nginx's 60s default
                            extraConfig = ''
                                proxy_buffering off;
                                proxy_request_buffering off;
                                client_max_body_size 0;
                                proxy_read_timeout 1h;
                                proxy_send_timeout 1h;
                            '';
                        };
                    };
                };
            })
        ]
    );
}
