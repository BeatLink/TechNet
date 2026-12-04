# Nginx ##############################################################################################################################################
#
# The host's web front: HTTPS on the standard ports, HSTS for the whole http block, and a default vhost that drops anything no other vhost
# claims. The certificate key is https_certificate_key in the host's nginx.yaml.
#

{ config, lib, ... }:
{
    options.technet.services.nginx.enable =
        lib.mkEnableOption "the nginx front with HSTS and a catch-all default vhost";

    config = lib.mkIf config.technet.services.nginx.enable {
        services.nginx = {
            enable = true;
            defaultHTTPListenPort = 80;
            defaultSSLListenPort = 443;

            # Browsers that reached a service over https keep to https for a day; kept short and without subdomains while plain http still answers.
            # Set once for the whole http block so it also reaches vhosts that NixOS modules define, such as FreshRSS and Roundcube. nginx drops every
            # inherited add_header at the first server or location that sets one of its own; such a block needs `add_header_inherit merge;` beside it.
            appendHttpConfig = ''
                add_header Strict-Transport-Security "max-age=86400" always;
            '';

            virtualHosts."_" = {
                default = true;
                addSSL = true;
                sslCertificate = config.technet.vhosts.certificate;
                sslCertificateKey = config.sops.secrets."https_certificate_key".path;
                # optionally return 444 to drop unmatched connections silently
                extraConfig = "return 444;";
            };
        };

        networking.firewall.allowedTCPPorts = [
            80 # Nginx Services
            443 # Nginx Services (HTTPS)
        ];

        sops.secrets.https_certificate_key = {
            sopsFile = "${config.technet.security.sops.path}/nginx.yaml";
            owner = "nginx";
            group = "nginx";
        };
    };
}
