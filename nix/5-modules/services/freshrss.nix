# FreshRSS ###########################################################################################################################################
#
# Self-hosted RSS/Atom feed aggregator with Fever API support.
#

{
    config,
    lib,
    ...
}:
let
    cfg = config.technet.services.freshrss;
in
{
    options.technet.services.freshrss = {
        enable = lib.mkEnableOption "FreshRSS feed aggregator";

        domain = lib.mkOption {
            type = lib.types.str;
            default = "freshrss.${lib.toLower config.networking.hostName}.technet";
            description = "HTTPS hostname for nginx.";
        };

        defaultUser = lib.mkOption {
            type = lib.types.str;
            default = "beatlink";
            description = "Default FreshRSS account created at setup.";
        };
    };

    config = lib.mkIf cfg.enable {
        technet.filesystems.storage.dependents = [
            "freshrss-config"
            "freshrss-updater"
        ];
        users.users.freshrss.uid = 996;
        users.groups.freshrss.gid = 996;
        # README: Feed updates will fail if IPV6 is disabled on the host system. This can be solved by setting the following
        #   ./data/config.php
        #         'curl_options' => array (
        #               CURLOPT_DNS_SERVERS => '8.8.8.8,1.1.1.1',
        #               CURLOPT_IPRESOLVE => CURL_IPRESOLVE_V4,
        #           ),

        sops.secrets.freshrss_password = {
            sopsFile = "${config.technet.security.sops.path}/freshrss.yaml";
            owner = "freshrss";
            group = "freshrss";
        };

        # X-Monitor's `freshrss` plugin authenticates to the Fever API as this same
        # (beatlink) user to check feed-refresh staleness. FreshRSS has no
        # separate declarative API-password option — it must be set once by hand
        # under Settings > Authentication > "API management" for this user, then
        # stored here to match, the same one-time-manual-step pattern as
        # Traccar's x-monitor account (see traccar.nix).
        sops.secrets.freshrss_api_password = {
            sopsFile = "${config.technet.security.sops.path}/freshrss.yaml";
            group = "x-monitor-credentials"; # Read by the `cat` the freshrss plugin runs on the X-Monitor host as the `x-monitor` user
            mode = "0440";
        };

        systemd.tmpfiles.settings."FreshRSS"."/Storage/Services/FreshRSS" = {
            d = {
                user = "freshrss";
                group = "freshrss";
                mode = "0750";
            };
            Z = {
                user = "freshrss";
                group = "freshrss";
                mode = "0750";
            };
        };

        services = {
            freshrss = {
                enable = true;
                baseUrl = "https://${cfg.domain}";
                dataDir = "/Storage/Services/FreshRSS/data";
                inherit (cfg) defaultUser;
                passwordFile = config.sops.secrets.freshrss_password.path;
                api.enable = true;
            };

            pihole-ftl.settings.dns.cnameRecords = lib.mkIf config.technet.services.piHole.enable [
                "${cfg.domain},${lib.toLower config.networking.hostName}.technet"
            ];

            nginx.virtualHosts.freshrss = lib.mkIf config.technet.services.nginx.enable {
                serverName = cfg.domain;
                addSSL = true;
                sslCertificate = config.technet.services.nginx.certificate;
                sslCertificateKey = config.sops.secrets."https_certificate_key".path;
            };
        };
    };
}
