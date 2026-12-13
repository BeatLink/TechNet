# Jackett ############################################################################################################################################
#
# Translates queries across torrent trackers into a single API, with optional FlareSolverr proxy for Cloudflare-challenged indexers.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.services.jackett;
in
{
    options.technet.services.jackett = {
        enable = lib.mkEnableOption "Jackett torrent tracker API proxy";

        domain = lib.mkOption {
            type = lib.types.str;
            default = "jackett.${lib.toLower config.networking.hostName}.technet";
            description = "HTTPS hostname for nginx.";
        };

        port = lib.mkOption {
            type = lib.types.port;
            default = 9117;
            description = "Loopback HTTP port for Jackett.";
        };

        flareSolverr = {
            enable = lib.mkEnableOption "FlareSolverr headless browser proxy for Cloudflare-challenged indexers";

            port = lib.mkOption {
                type = lib.types.port;
                default = 8191;
                description = "Loopback HTTP port for FlareSolverr.";
            };
        };
    };

    config = lib.mkIf cfg.enable (
        lib.mkMerge [
            { technet.filesystems.storage.dependents = [ "jackett" ]; }

            # Jackett ################################################################################################################################
            {
                services.jackett = {
                    enable = true;
                    dataDir = "/Storage/Services/Jackett";
                    inherit (cfg) port;
                };

                systemd.services.jackett.serviceConfig = {
                    ExecStart = lib.mkForce (
                        "${config.services.jackett.package}/bin/Jackett --NoUpdates --ListenPrivate"
                        + " --Port ${toString config.services.jackett.port}"
                        + " --DataFolder '${config.services.jackett.dataDir}'"
                    );
                };

                technet.services.nginx.vhosts.jackett = lib.mkIf config.technet.services.nginx.enable {
                    inherit (cfg) domain port;
                    authelia = config.technet.services.authelia.enable;
                };
            }

            # FlareSolverr ###########################################################################################################################
            (lib.mkIf cfg.flareSolverr.enable {
                services.flaresolverr = {
                    enable = true;
                    inherit (cfg.flareSolverr) port;
                };

                systemd.services.flaresolverr.environment.HOST = "127.0.0.1"; # Upstream binds 0.0.0.0, reachable over WireGuard if the firewall ever opens

                systemd.services.jackett = {
                    after = [ "flaresolverr.service" ];
                    serviceConfig.ExecStartPre = [
                        (lib.getExe (
                            pkgs.writeShellApplication {
                                name = "jackett-set-flaresolverr-url";
                                runtimeInputs = [
                                    pkgs.jq
                                    pkgs.coreutils
                                ];
                                text = ''
                                    conf='${config.services.jackett.dataDir}/ServerConfig.json'
                                    [ -f "$conf" ] || exit 0 # Jackett writes it on first run, after this point

                                    jq --arg url 'http://127.0.0.1:${toString config.services.flaresolverr.port}' \
                                        '.FlareSolverrUrl = $url' "$conf" > "$conf.new"
                                    mv -f "$conf.new" "$conf"
                                '';
                            }
                        ))
                    ];
                };
            })
        ]
    );
}
