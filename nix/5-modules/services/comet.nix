# Comet ##############################################################################################################################################
#
# Stremio addon that searches Jackett for a title and hands Stremio the torrents to stream directly, with no debrid service.
# Pairs with stremio.nix, whose streaming server plays what this finds.
#

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.services.comet;
    jackettConfig = "${config.services.jackett.dataDir}/ServerConfig.json";
in
{
    imports = [ inputs.comet.nixosModules.default ];

    options.technet.services.comet = {
        enable = lib.mkEnableOption "Comet Stremio torrent-scraping addon";

        domain = lib.mkOption {
            type = lib.types.str;
            default = "comet.${lib.toLower config.networking.hostName}.technet";
            description = "Public HTTPS hostname for Comet.";
        };

        port = lib.mkOption {
            type = lib.types.port;
            default = 9119;
            description = "Loopback HTTP port for Comet.";
        };
    };

    config = lib.mkIf cfg.enable (
        lib.mkMerge [

            # Addon ##################################################################################################################################
            {
                nixpkgs.overlays = [ inputs.comet.overlays.default ];

                services.comet = {
                    enable = true;
                    inherit (cfg) port;
                    database.createLocally = true;
                    settings = {
                        PUBLIC_BASE_URL = "https://${cfg.domain}";
                        SCRAPE_TORRENTIO = "live";
                    }
                    // lib.optionalAttrs config.services.jackett.enable {
                        SCRAPE_JACKETT = "live";
                        JACKETT_URL = "http://127.0.0.1:${toString config.services.jackett.port}";
                    };
                };
            }

            # Jackett wiring #########################################################################################################################
            (lib.mkIf config.services.jackett.enable {
                systemd.services.comet = {
                    after = [ "jackett.service" ];
                    wants = [ "jackett.service" ];

                    serviceConfig = {
                        RuntimeDirectory = "comet";
                        EnvironmentFile = [ "-/run/comet/env" ]; # The dash lets the ExecStartPre below run before the file exists
                        ExecStartPre = [
                            (
                                "+"
                                + lib.getExe (
                                    pkgs.writeShellApplication {
                                        name = "comet-read-jackett-api-key";
                                        runtimeInputs = [ pkgs.jq ];
                                        text = ''
                                            umask 077
                                            key=$(jq -er '.APIKey' '${jackettConfig}')
                                            printf 'JACKETT_API_KEY=%s\n' "$key" > /run/comet/env
                                        '';
                                    }
                                )
                            )
                        ];
                    };
                };
            })

            # Reverse Proxy ##########################################################################################################################
            (lib.mkIf config.technet.services.nginx.enable {
                technet.services.nginx.vhosts.comet = {
                    inherit (cfg) domain;
                    port = config.services.comet.port;
                };
            })
        ]
    );
}
