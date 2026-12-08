# Radicale ###########################################################################################################################################
#
# Lightweight CardDAV/CalDAV server for contacts, calendars, and tasks.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.services.radicale;
in
{
    options.technet.services.radicale = {
        enable = lib.mkEnableOption "Radicale CalDAV/CardDAV server";

        domain = lib.mkOption {
            type = lib.types.str;
            default = "radicale.${lib.toLower config.networking.hostName}.technet";
            description = "HTTPS hostname for nginx.";
        };

        port = lib.mkOption {
            type = lib.types.port;
            default = 5232;
            description = "Loopback HTTP port for Radicale.";
        };
    };

    config = lib.mkIf cfg.enable (
        lib.mkMerge [
            { technet.filesystems.storage.dependents = [ "radicale" ]; }

            # Radicale ###############################################################################################################################
            {
                users.users.radicale.uid = 987;
                users.groups.radicale.gid = 985;

                services.radicale = {
                    enable = true;
                    settings = {
                        server = {
                            hosts = [ "127.0.0.1:${toString cfg.port}" ];
                        };
                        auth = {
                            type = "htpasswd";
                            htpasswd_filename = "/Storage/Services/Radicale/data/users";
                            htpasswd_encryption = "bcrypt";
                        };
                        storage = {
                            filesystem_folder = "/Storage/Services/Radicale/data/collections";
                        };
                    };
                };

                systemd.tmpfiles.settings."Radicale"."/Storage/Services/Radicale" = {
                    d = {
                        user = "radicale";
                        group = "radicale";
                        mode = "0750";
                    };
                    Z = {
                        user = "radicale";
                        group = "radicale";
                        mode = "0750";
                    };
                };

                technet.services.nginx.vhosts.radicale = lib.mkIf config.technet.services.nginx.enable {
                    inherit (cfg) domain port;
                };
            }

            # X-Monitor Probe Account ################################################################################################################
            (lib.mkIf config.technet.services.xMonitor.server.enable {
                # Owned by `x-monitor`, because HTTP-style plugins evaluate `password_command` on the X-Monitor host as `x-monitor`.
                sops.secrets.radicale_x_monitor_password = {
                    sopsFile = "${config.technet.security.sops.path}/radicale.yaml";
                    owner = "x-monitor";
                };

                # Updates only the `x-monitor` line in the otherwise manually-managed htpasswd file.
                systemd.services.radicale-x-monitor-htpasswd = {
                    description = "Provision X-Monitor's Radicale probe account";
                    before = [ "radicale.service" ];
                    wantedBy = [ "radicale.service" ];
                    serviceConfig = {
                        Type = "oneshot";
                        User = "radicale";
                        Group = "radicale";
                        LoadCredential = "x_monitor_password:${config.sops.secrets.radicale_x_monitor_password.path}";
                    };
                    script = ''
                        ${pkgs.apacheHttpd}/bin/htpasswd -bB \
                            /Storage/Services/Radicale/data/users \
                            x-monitor "$(cat "$CREDENTIALS_DIRECTORY/x_monitor_password")"
                    '';
                };
            })
        ]
    );
}
