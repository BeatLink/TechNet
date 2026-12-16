# Dispatcharr ########################################################################################################################################
#
# IPTV, EPG and VOD manager that Jellyfin reads as an HDHomeRun tuner. The upstream image's processes run as separate units here: uWSGI for the
# web app and stream proxy, Daphne for websockets, two Celery workers and Celery beat, over local PostgreSQL and Redis.
# The app hardcodes /data, so every unit sees /Storage/Services/Dispatcharr there through a private bind mount.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.services.dispatcharr;
    app = import ../../6-lib/dispatcharr { inherit pkgs lib; };
    inherit (app.passthru) pythonEnv uwsgi;
    dataDir = "/Storage/Services/Dispatcharr";
    redisPort = 6390;

    environment = {
        DJANGO_SETTINGS_MODULE = "dispatcharr.settings";
        PYTHONPATH = "${app}";
        POSTGRES_HOST = "/run/postgresql";
        POSTGRES_DB = "dispatcharr";
        POSTGRES_USER = "dispatcharr";
        POSTGRES_PASSWORD = "";
        REDIS_HOST = "127.0.0.1";
        REDIS_PORT = toString redisPort;
        DISPATCHARR_ENV = "aio";
        DISPATCHARR_LOG_DIR = "/data/logs";
        DISPATCHARR_TIME_ZONE = if config.time.timeZone != null then config.time.timeZone else "UTC";
        USE_NGINX_ACCEL = "false";
        LIBVA_DRIVER_NAME = "iHD";
    };

    # Runs a Dispatcharr command with the Django secret key generated on first start and kept in /data.
    withSecret = pkgs.writeShellScript "dispatcharr-with-secret" ''
        set -eu
        if [ ! -s /data/jwt ]; then
            umask 077
            ${pythonEnv.interpreter} -c 'import secrets; print(secrets.token_urlsafe(64))' > /data/jwt.tmp
            mv /data/jwt.tmp /data/jwt
        fi
        DJANGO_SECRET_KEY="$(tr -d '\r\n' < /data/jwt)"
        export DJANGO_SECRET_KEY
        exec "$@"
    '';

    uwsgiIni = pkgs.writeText "dispatcharr-uwsgi.ini" ''
        [uwsgi]
        plugins-dir = ${uwsgi}/lib/uwsgi
        plugins = python3,gevent
        home = ${pythonEnv}
        chdir = ${app}
        module = dispatcharr.wsgi:application
        master = true
        die-on-term = true
        need-app = true
        http = 127.0.0.1:${toString cfg.port}
        http-keepalive = 1
        buffer-size = 65536
        post-buffering = 4096
        http-timeout = 600
        socket-timeout = 600
        lazy-apps = true
        workers = 4
        gevent = 400
        gevent-early-monkey-patch = true
        import = dispatcharr.gevent_patch
        thunder-lock = true
        static-map = /static=${app}/static
        log-4xx = true
        log-5xx = true
    '';

    celery = "${pythonEnv}/bin/celery --quiet -A dispatcharr";

    mkUnit =
        description: exec: extra:
        lib.recursiveUpdate {
            inherit description environment;
            wantedBy = [ "multi-user.target" ];
            requires = [
                "dispatcharr-setup.service"
                "redis-dispatcharr.service"
            ];
            after = [
                "dispatcharr-setup.service"
                "redis-dispatcharr.service"
                "postgresql.service"
                "network-online.target"
            ];
            wants = [ "network-online.target" ];
            path = runtimePath;
            serviceConfig = {
                ExecStart = "${withSecret} ${exec}";
                User = "dispatcharr";
                Group = "dispatcharr";
                WorkingDirectory = app;
                BindPaths = [ "${dataDir}:/data" ];
                Restart = "on-failure";
                RestartSec = 5;
                LimitNOFILE = 65536;
            };
        } extra;

    runtimePath = [
        pkgs.jellyfin-ffmpeg
        pkgs.vlc
        pythonEnv
        config.services.postgresql.package
    ];
in
{
    options.technet.services.dispatcharr = {
        enable = lib.mkEnableOption "Dispatcharr IPTV and EPG manager";

        port = lib.mkOption {
            type = lib.types.port;
            default = 5656;
            description = "Loopback HTTP port of Dispatcharr's uWSGI, which the vhost and local tuners use.";
        };
    };

    config = lib.mkIf cfg.enable (
        lib.mkMerge [

            # Backing Services #######################################################################################################################
            {
                users = {
                    groups.dispatcharr.gid = 938;
                    groups.redis-dispatcharr.gid = 937;
                    users.redis-dispatcharr.uid = 937;
                    users.dispatcharr = {
                        uid = 938;
                        isSystemUser = true;
                        group = "dispatcharr";
                        extraGroups = [
                            "render"
                            "video"
                        ];
                    };
                };

                users.users.nginx.extraGroups = lib.mkIf config.services.nginx.enable [ "dispatcharr" ];

                technet.services.postgresql.enable = true;
                services.postgresql = {
                    enable = true;
                    ensureDatabases = [ "dispatcharr" ];
                    ensureUsers = [
                        {
                            name = "dispatcharr";
                            ensureDBOwnership = true;
                        }
                    ];
                };

                services.redis.servers.dispatcharr = {
                    enable = true;
                    port = redisPort;
                    bind = "127.0.0.1";
                    settings.timeout = 300;
                };

                technet.filesystems.storage.dependents = [
                    "dispatcharr-setup"
                    "dispatcharr"
                    "dispatcharr-daphne"
                    "dispatcharr-celery"
                    "dispatcharr-celery-dvr"
                    "dispatcharr-celery-beat"
                ];

                systemd.tmpfiles.settings."Dispatcharr" =
                    lib.genAttrs
                        (
                            [ dataDir ]
                            ++ map (d: "${dataDir}/${d}") [
                                "backups"
                                "cache"
                                "epgs"
                                "logos"
                                "logs"
                                "m3us"
                                "models"
                                "plugins"
                                "recordings"
                                "scripts"
                                "uploads"
                                "uploads/epgs"
                                "uploads/m3us"
                            ]
                        )
                        (_: {
                            d = {
                                user = "dispatcharr";
                                group = "dispatcharr";
                                mode = "0750";
                            };
                        });
            }

            # Application ############################################################################################################################
            {
                systemd.services = {
                    dispatcharr-setup =
                        mkUnit "Dispatcharr database migrations"
                            "${pythonEnv.interpreter} ${app}/manage.py migrate --noinput"
                            {
                                requires = [ "postgresql-setup.service" ];
                                after = [
                                    "postgresql.service"
                                    "postgresql-setup.service"
                                ];
                                environment.DISPATCHARR_SKIP_REDIS_CACHE = "1";
                                serviceConfig = {
                                    Type = "oneshot";
                                    RemainAfterExit = true;
                                    Restart = "no";
                                };
                            };

                    dispatcharr = mkUnit "Dispatcharr web app and stream proxy" "${uwsgi}/bin/uwsgi --ini ${uwsgiIni}" {
                        serviceConfig.KillSignal = "SIGINT";
                    };

                    dispatcharr-daphne =
                        mkUnit "Dispatcharr websockets"
                            "${pythonEnv}/bin/daphne -b 127.0.0.1 -p 8001 dispatcharr.asgi:application"
                            { };

                    dispatcharr-celery =
                        mkUnit "Dispatcharr Celery worker"
                            "${pkgs.coreutils}/bin/nice -n 5 ${celery} worker -Q celery,plugins -n default@%H --autoscale=6,1"
                            { };

                    dispatcharr-celery-dvr =
                        mkUnit "Dispatcharr Celery DVR worker"
                            "${pkgs.coreutils}/bin/nice -n 5 ${celery} worker -Q dvr -n dvr@%H --pool=threads --concurrency=20"
                            { };

                    dispatcharr-celery-beat =
                        mkUnit "Dispatcharr Celery beat"
                            "${pkgs.coreutils}/bin/nice -n 5 ${celery} beat -s /data/celerybeat-schedule"
                            { };
                };
            }

            # Reverse Proxy ##########################################################################################################################
            {
                technet.services.nginx.vhosts.dispatcharr = {
                    inherit (cfg) port;
                    extraConfig = {
                        extraConfig = ''
                            client_max_body_size 0;
                        '';
                        locations = {
                            "/" = {
                                proxyPass = "http://127.0.0.1:${toString cfg.port}";
                                recommendedProxySettings = true;
                                extraConfig = ''
                                    proxy_buffering off;
                                    proxy_request_buffering off;
                                    proxy_read_timeout 300s;
                                    proxy_send_timeout 300s;
                                '';
                            };
                            "/ws/" = {
                                proxyPass = "http://127.0.0.1:8001";
                                proxyWebsockets = true;
                                recommendedProxySettings = true;
                            };
                            "/assets/".root = "${app}/static";
                            "/static/".root = "${app}";
                            "/logos/".alias = "${dataDir}/logos/";
                            "~ ^/admin(?!/[^/]+/[^/]+/?$)(?:/|$)".return = "301 /login";
                        };
                    };
                };
            }
        ]
    );
}
