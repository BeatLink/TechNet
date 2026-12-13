# Dispatcharr built from source: the Django app with its collected static files and React frontend, the Python it runs on, and a uWSGI with gevent.
# Upstream only ships a Docker image, so the app tree, interpreter and uWSGI here stand in for its /app, /dispatcharrpy and pip-installed uWSGI.

{ pkgs, lib }:
let
    version = "0.34.1";

    src = pkgs.fetchFromGitHub {
        owner = "Dispatcharr";
        repo = "Dispatcharr";
        tag = "v${version}";
        hash = "sha256-hOAzNLMFHAI2HSRZ5q2ogoc+FkAK4s1kYKjuV1NUd+0=";
    };

    # Python -----------------------------------------------------------------------------------------------------------------------------------------
    # Overriding the interpreter instead would change every Python package's hash and rebuild torch and the rest of the set from source
    python = pkgs.python3;

    pythonPackages = python.pkgs.overrideScope (
        pyFinal: pyPrev: {
            django = pyFinal.django_6_0;
            daphne = python.pkgs.daphne;

            django-db-geventpool = pyFinal.buildPythonPackage rec {
                pname = "django-db-geventpool";
                version = "4.0.8";
                pyproject = true;
                src = pkgs.fetchPypi {
                    pname = "django_db_geventpool";
                    inherit version;
                    hash = "sha256-jqEA5IFRUnL3bHf03zuzQBzoOMl1SXgtDTD6+ZDQy/Q=";
                };
                build-system = [ pyFinal.hatchling ];
                dependencies = [ pyFinal.django ];
                doCheck = false;
            };
        }
    );

    pythonEnv = python.buildEnv.override {
        extraLibs =
            with pythonPackages;
            [
                django
                psycopg
                celery
                redis
                djangorestframework
                requests
                psutil
                pillow
                drf-spectacular
                (toPythonModule pkgs.streamlink)
                python-vlc
                yt-dlp
                gevent
                django-db-geventpool
                daphne
                django-cors-headers
                djangorestframework-simplejwt
                m3u8
                rapidfuzz
                regex
                tzlocal
                pytz
                python.pkgs.torch
                python.pkgs.sentence-transformers
                channels
                channels-redis
                django-filter
                django-redis
                django-celery-beat
                lxml
                packaging
            ]
            ++ psycopg.optional-dependencies.pool or [ ]
            ++ celery.optional-dependencies.redis or [ ];
    };

    # uWSGI ------------------------------------------------------------------------------------------------------------------------------------------
    uwsgi = (pkgs.uwsgi.override { plugins = [ "python3" ]; }).overrideAttrs (old: {
        postBuild = (old.postBuild or "") + ''
            ${python.pythonOnBuildForHost.interpreter} uwsgiconfig.py --plugin plugins/gevent nixos gevent
        '';
    });

    # Frontend ---------------------------------------------------------------------------------------------------------------------------------------
    frontend = pkgs.buildNpmPackage {
        pname = "dispatcharr-frontend";
        inherit version;
        src = "${src}/frontend";
        npmDepsHash = "sha256-e9RjdMVqSshNCXQq11lYY03oNm05T89P3J5WYuwMrME=";
        installPhase = ''
            runHook preInstall
            cp -r dist $out
            runHook postInstall
        '';
    };

    # App --------------------------------------------------------------------------------------------------------------------------------------------
    app = pkgs.stdenv.mkDerivation {
        pname = "dispatcharr";
        inherit version src;

        nativeBuildInputs = [ pythonEnv ];

        buildPhase = ''
            runHook preBuild
            rm -rf frontend
            mkdir frontend
            cp -r ${frontend} frontend/dist
            chmod -R u+w frontend/dist
            DJANGO_SECRET_KEY=build DISPATCHARR_SKIP_REDIS_CACHE=1 DISPATCHARR_LOG_DIR=$TMPDIR \
                python manage.py collectstatic --noinput
            runHook postBuild
        '';

        installPhase = ''
            runHook preInstall
            mkdir -p $out
            cp -r . $out/
            runHook postInstall
        '';

        passthru = {
            inherit pythonEnv uwsgi frontend;
        };

        meta = {
            description = "IPTV stream, EPG and VOD manager with HDHomeRun emulation";
            homepage = "https://github.com/Dispatcharr/Dispatcharr";
            license = lib.licenses.agpl3Only;
            platforms = lib.platforms.linux;
        };
    };
in
app
