# Host Vhosts ########################################################################################################################################
#
# Names the web services a host runs itself as <name>.<host>.technet, served over HTTPS by a local nginx and proxied to loopback.
# The certificate is https-certificate.crt in the host's secrets directory and must cover *.<host>.technet; its key is in nginx.yaml there.
#

{
    config,
    lib,
    ...
}:
let
    cfg = config.technet.vhosts;
    domainOf = name: "${name}.${lib.toLower config.networking.hostName}.technet";
in
{
    options.technet.vhosts = {
        certificate = lib.mkOption {
            type = lib.types.path;
            default = "${config.technet.security.sops.path}/https-certificate.crt";
            defaultText = lib.literalExpression ''"''${config.technet.security.sops.path}/https-certificate.crt"'';
            description = "PEM certificate for *.<host>.technet, signed by the TechNet root CA.";
        };

        ports = lib.mkOption {
            type = lib.types.attrsOf lib.types.port;
            default = { };
            description = "Loopback port of each service, keyed by the subdomain it is served under.";
            example = {
                syncthing = 8384;
            };
        };
    };

    config = lib.mkIf (cfg.ports != { }) {
        sops.secrets.https_certificate_key = {
            sopsFile = "${config.technet.security.sops.path}/nginx.yaml";
            owner = "nginx";
            group = "nginx";
        };

        # recommendedProxySettings stays off: the upstream then sees Host 127.0.0.1:<port>, which a loopback-bound Syncthing GUI insists on
        services.nginx = {
            enable = true;
            virtualHosts = lib.mapAttrs' (
                name: port:
                lib.nameValuePair (domainOf name) {
                    forceSSL = true;
                    sslCertificate = cfg.certificate;
                    sslCertificateKey = config.sops.secrets.https_certificate_key.path;
                    locations."/" = {
                        proxyPass = "http://127.0.0.1:${toString port}";
                        proxyWebsockets = true;
                    };
                }
            ) cfg.ports;
        };

        networking.firewall.allowedTCPPorts = [
            80
            443
        ];

        # In the host's own hosts file, so its services keep their names while Pi-hole on Heimdall is unreachable
        networking.hosts."127.0.0.1" = map domainOf (lib.attrNames cfg.ports);
    };
}
