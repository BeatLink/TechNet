# Syncthing Desktop ##################################################################################################################################

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.technet.syncthingDesktop;
in
{
    options.technet.apps.technet.syncthingDesktop.enable =
        lib.mkEnableOption "user-session Syncthing, tray applet, API key sync, and local nginx vhost";

    config = lib.mkIf cfg.enable {
        # TEMPORARY: nixpkgs ships qtutilities 6.24.0's fix-quick-controls-style-module-name.patch with a wrong hash, which fails the tray's build.
        # Fixed upstream by NixOS/nixpkgs#603194; remove this overlay once the flake's nixos-unstable includes it.
        nixpkgs.overlays = [
            (_: prev: {
                qt6Packages = prev.qt6Packages.overrideScope (
                    _: qprev: {
                        qtutilities = qprev.qtutilities.overrideAttrs (old: {
                            patches = map (
                                patch:
                                if (patch.name or "") == "fix-quick-controls-style-module-name.patch" then
                                    prev.fetchpatch {
                                        name = "fix-quick-controls-style-module-name.patch";
                                        url = "https://github.com/Martchus/qtutilities/commit/4ab34adf6d8ab95cce2c49bf4ee3478eb9981fae.diff";
                                        hash = "sha256-Sk1ecwlQ69jtEO1rU3oUD9qK2YQ/rPCKzpUg7iROrsk=";
                                    }
                                else
                                    patch
                            ) (old.patches or [ ]);
                        });
                    }
                );
            })
        ];

        technet.desktop.apps.syncthingtray = {
            description = "Syncthing Tray";
            command = "${pkgs.syncthingtray-minimal}/bin/syncthingtray";
            args = [ "--wait" ];
            desktopFile = "${pkgs.syncthingtray-minimal}/share/applications/syncthingtray.desktop";
        };

        sops.secrets = {
            syncthing_cert = {
                sopsFile = "${config.technet.security.sops.path}/syncthing.yaml";
                owner = "beatlink";
            };
            syncthing_key = {
                sopsFile = "${config.technet.security.sops.path}/syncthing.yaml";
                owner = "beatlink";
            };
            syncthing_gui_password = {
                sopsFile = "${config.technet.security.sops.commonPath}/syncthing.yaml";
                owner = "beatlink";
            };
            syncthing_api_key = {
                sopsFile = "${config.technet.security.sops.path}/syncthing.yaml";
                owner = "beatlink";
            };
        };

        technet.services.nginx.vhosts.syncthing = {
            port = 8384;
            forceSSL = true;
            proxyHeaders = false;
        };

        home-manager.users.beatlink =
            { lib, pkgs, ... }:
            {
                home = {
                    packages = with pkgs; [
                        syncthingtray-minimal
                        libxcb
                    ];
                    persistence."/Storage/Apps/TechNet/SyncThing" = {
                        directories = [ ".local/state/syncthing" ];
                        files = [ ".config/syncthingtray.ini" ];
                    };
                };

                systemd.user = {
                    services = {
                        syncthingtray.Unit = {
                            Requires = [ "tray.target" ];
                            After = [ "tray.target" ];
                        };

                        syncthing-api-key = {
                            Unit = {
                                Description = "Apply Syncthing's API key from sops";
                                After = [ "syncthing-init.service" ];
                                Wants = [ "syncthing-init.service" ];
                                X-Restart-Triggers = [
                                    (builtins.hashFile "sha256" "${config.technet.security.sops.path}/syncthing.yaml")
                                ];
                            };
                            Service = {
                                Type = "oneshot";
                                RuntimeDirectory = "syncthing-api-key";
                                RuntimeDirectoryMode = "0700";
                                ExecStart = "${pkgs.writeShellScript "syncthing-api-key" (
                                    config.technet.services.syncthing.applyApiKeyScript {
                                        config_file = "/home/beatlink/.local/state/syncthing/config.xml";
                                        key_file = config.sops.secrets.syncthing_api_key.path;
                                    }
                                )}";
                                ExecStartPost = "${pkgs.writeShellScript "syncthing-tray-api-key" ''
                                    set -euo pipefail
                                    ini="$HOME/.config/syncthingtray.ini"
                                    [ -f "$ini" ] || exit 0
                                    ${pkgs.gawk}/bin/awk 'NR == FNR { key = $0; next } /apiKey=@ByteArray\(.+\)$/ { sub(/=.*/, "=@ByteArray(" key ")") } { print }' \
                                        "${config.sops.secrets.syncthing_api_key.path}" "$ini" > "$RUNTIME_DIRECTORY/tray.ini"
                                    if ${pkgs.diffutils}/bin/cmp -s "$RUNTIME_DIRECTORY/tray.ini" "$ini"; then
                                        exit 0
                                    fi
                                    tray_was_active=0
                                    if systemctl --user is-active --quiet syncthingtray.service; then
                                        tray_was_active=1
                                    fi
                                    systemctl --user stop syncthingtray.service
                                    cat "$RUNTIME_DIRECTORY/tray.ini" > "$ini"
                                    if [ "$tray_was_active" = 1 ]; then
                                        systemctl --user start --no-block syncthingtray.service
                                    fi
                                ''}";
                            };
                            Install.WantedBy = [ "default.target" ];
                        };

                        syncthing.Service = config.technet.services.syncthing.serviceConfig // {
                            Environment = lib.mapAttrsToList (
                                name: value: "${name}=${value}"
                            ) config.technet.services.syncthing.environment;
                        };
                    };

                    targets.tray.Unit = {
                        Description = "Home Manager System Tray";
                        Requires = [ "graphical-session-pre.target" ];
                    };
                };

                services.syncthing = {
                    enable = true;
                    cert = config.sops.secrets.syncthing_cert.path;
                    key = config.sops.secrets.syncthing_key.path;
                    guiCredentials = {
                        username = "beatlink";
                        passwordFile = config.sops.secrets.syncthing_gui_password.path;
                    };
                    overrideDevices = true;
                    overrideFolders = true;
                    settings = config.technet.services.syncthing.settings;
                };
            };
    };
}
