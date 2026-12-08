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

    # Definition overrides for indexers whose packaged definitions predate a domain or layout change; bump commit and hashes together, and drop an
    # entry once a package upgrade catches up.
    definitionCommit = "d0d2362905ee577482697359a20a7932d52b9458";
    definitionOverrides = {
        "52bt" = "191lyls18cyzs0hrbd1kfmxbfqys9596g1m0hgm8ljxm3yjq207x";
        "linuxtracker" = "11gi2r26xbkwkzpq42hqpi4nxcf0cmx3mmqca9kfppia2cjj7sli";
        "torrent9" = "0s86qk42hcx5w6jcaz0x4yydifby7cdzmhc9yyhhi24f4i8ar4sk";
    };
    definitionFile =
        name: sha256:
        pkgs.fetchurl {
            url = "https://raw.githubusercontent.com/Jackett/Jackett/${definitionCommit}/src/Jackett.Common/Definitions/${name}.yml";
            inherit sha256;
        };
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

                    # Jackett resolves its custom cardigann/definitions/ dir against the process cwd, so without this it looks in / and loads no overrides
                    WorkingDirectory = config.services.jackett.dataDir;

                    # Installs the pinned definition overrides where the WorkingDirectory setting above makes Jackett look for them.
                    ExecStartPre = [
                        (lib.getExe (
                            pkgs.writeShellApplication {
                                name = "jackett-install-definition-overrides";
                                runtimeInputs = [ pkgs.coreutils ];
                                text = lib.concatMapStringsSep "\n" (name: ''
                                    install -Dm644 ${definitionFile name definitionOverrides.${name}} \
                                        '${config.services.jackett.dataDir}/cardigann/definitions/${name}.yml'
                                '') (lib.attrNames definitionOverrides);
                            }
                        ))
                    ];
                };

                technet.services.nginx.vhosts.jackett = lib.mkIf config.technet.services.nginx.enable {
                    inherit (cfg) domain port;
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
