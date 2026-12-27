# Calibre-Web-NextGen ################################################################################################################################
#
# eBook viewing, OPDS feed, and library management backed by /Storage/Files/15-Fun/eBooks/Calibre/Library.
# https://github.com/new-usemame/Calibre-Web-NextGen
#

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.services.calibreWeb;
in
{
    imports = [ inputs.calibre-web-nextgen.nixosModules.default ];

    options.technet.services.calibreWeb = {
        enable = lib.mkEnableOption "Calibre-Web-NextGen eBook library server";

        domain = lib.mkOption {
            type = lib.types.str;
            default = "calibre-web.${lib.toLower config.networking.hostName}.technet";
            description = "HTTPS hostname for nginx.";
        };

        port = lib.mkOption {
            type = lib.types.port;
            default = 8083;
            description = "Loopback HTTP port for Calibre-Web-NextGen.";
        };
    };

    config = lib.mkIf cfg.enable {
        # TEMPORARY: flask-principal 0.5.0 does not build with flit-core 4.2, which rejects its misspelt `author` key.
        # Fixed upstream by NixOS/nixpkgs#607175, whose patch this repeats; remove this overlay once the flake's nixos-unstable includes it.
        nixpkgs.overlays = [
            (_: prev: {
                pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
                    (_: pyprev: {
                        flask-principal = pyprev.flask-principal.overridePythonAttrs {
                            postPatch = ''
                                substituteInPlace pyproject.toml \
                                    --replace-fail 'author = [{ name = "Ali Afshar" }]' 'authors = [{ name = "Ali Afshar" }]' \
                                    --replace-fail 'requires = ["flit_core<4"]' 'requires = ["flit_core"]'
                            '';
                        };
                        # Same cause, fixed upstream by NixOS/nixpkgs#607230.
                        flask-dance = pyprev.flask-dance.overridePythonAttrs {
                            postPatch = ''
                                substituteInPlace pyproject.toml --replace-fail 'flit_core >=3.2,<4' 'flit_core'
                            '';
                        };
                        # Rejects importlib-metadata 10, fixed upstream by NixOS/nixpkgs#607216.
                        comicapi = pyprev.comicapi.overridePythonAttrs (old: {
                            pythonRelaxDeps = old.pythonRelaxDeps ++ [ "importlib-metadata" ];
                        });
                        # These fail on a busy builder: a job more than a second late counts as missed.
                        apscheduler = pyprev.apscheduler.overridePythonAttrs (old: {
                            disabledTests = old.disabledTests ++ [
                                "test_max_instances"
                                "test_submit_job"
                            ];
                        });
                    })
                ];
            })
        ];

        technet.filesystems.storage.dependents = [
            "calibre-web-nextgen"
            "calibre-web-nextgen-auto-zipper"
            "calibre-web-nextgen-checksums"
            "calibre-web-nextgen-ingest"
            "calibre-web-nextgen-metadata"
            "calibre-web-nextgen-preview-cache"
        ];
        users.users."calibre-web".uid = 981;
        users.groups."calibre-web".gid = 977;
        users.groups.ebooks.gid = 972;
        users.users.beatlink.extraGroups = lib.mkIf config.technet.users.beatlink.enable [ "ebooks" ];

        # X-Monitor's `calibre_web` plugin authenticates to /opds as this account to confirm the DB layer serves a real book feed;
        # create an "x-monitor" user once by hand under Admin > User Management with Guest/Download-only permissions to match.
        sops.secrets.calibre_web_x_monitor_password = {
            sopsFile = "${config.technet.security.sops.path}/calibre-web.yaml";
            group = "x-monitor-credentials"; # Read by whichever X-Monitor transport runs the `cat` — the agent today, x-monitor-access as fallback
            mode = "0440";
        };

        services.calibre-web-nextgen = {
            enable = true;
            inherit (cfg) port;
            listenAddress = "127.0.0.1"; # Only nginx reaches it; exposed directly over WireGuard it holds half-open requests forever
            configDir = "/Storage/Services/Calibre-Web/config";
            libraryDir = "/Storage/Files/15-Fun/eBooks/Calibre/Library";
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
            "/Storage/Files/15-Fun/eBooks".d = {
                user = "beatlink";
                group = "ebooks";
                mode = "2775";
            };
            "/Storage/Files/15-Fun/eBooks/Calibre/Library".d = {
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
                    unitConfig.RequiresMountsFor = [ "/Storage/Files/15-Fun/eBooks" ];
                    serviceConfig.Type = "oneshot";
                    script = ''
                        ${pkgs.findutils}/bin/find /Storage/Files/15-Fun/eBooks \! -group ebooks \
                            -exec ${pkgs.coreutils}/bin/chgrp ebooks {} + 2>/dev/null || true
                        ${pkgs.findutils}/bin/find /Storage/Files/15-Fun/eBooks -type d \! -perm -g+rwxs \
                            -exec ${pkgs.coreutils}/bin/chmod g+rwxs {} + 2>/dev/null || true
                        ${pkgs.findutils}/bin/find /Storage/Files/15-Fun/eBooks -type f \! -perm -g+rw \
                            -exec ${pkgs.coreutils}/bin/chmod g+rw {} + 2>/dev/null || true
                    '';
                };
            };

        technet.services.nginx.vhosts.calibre-web = lib.mkIf config.technet.services.nginx.enable {
            inherit (cfg) domain port;
        };
    };
}
