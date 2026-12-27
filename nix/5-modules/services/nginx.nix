# Nginx ##############################################################################################################################################
#
# The host's web front. Every service a host puts behind HTTPS is a vhost here, named <name>.<host>.technet unless it gives its own domain, and
# proxied to its port on loopback or on another host over WireGuard. The certificate is https-certificate.crt in the host's secrets directory and
# must cover *.<host>.technet; its key is https_certificate_key in nginx.yaml there.
#
# `enable` adds the front a public-facing host wants on top: HSTS for the whole http block and a default vhost that drops anything no other vhost
# claims. Vhosts alone run nginx without it.
#

{ config, lib, ... }:
let
    cfg = config.technet.services.nginx;
    hostName = lib.toLower config.networking.hostName;
    serving = cfg.enable || cfg.vhosts != { };
in
{
    options.technet.services.nginx = {
        enable = lib.mkEnableOption "the nginx front with HSTS and a catch-all default vhost";

        certificate = lib.mkOption {
            type = lib.types.path;
            default = "${config.technet.security.sops.path}/https-certificate.crt";
            defaultText = lib.literalExpression ''"''${config.technet.security.sops.path}/https-certificate.crt"'';
            description = "PEM certificate for *.<host>.technet, signed by the TechNet root CA.";
        };

        autheliaEndpoint = lib.mkOption {
            type = lib.types.str;
            default = "http://127.0.0.1:${toString config.technet.services.authelia.port}";
            defaultText = lib.literalExpression ''"http://127.0.0.1:''${toString config.technet.services.authelia.port}"'';
            description = "Authelia instance that vhosts with `authelia` on ask whether a request is signed in.";
        };

        localNames = lib.mkEnableOption "pinning this host's vhost domains to loopback in its own hosts file, so they keep resolving while Pi-hole is out of reach";

        vhosts = lib.mkOption {
            default = { };
            description = "Services proxied behind HTTPS, keyed by the subdomain they are served under.";
            type = lib.types.attrsOf (
                lib.types.submodule (
                    { name, ... }:
                    {
                        options = {
                            port = lib.mkOption {
                                type = lib.types.port;
                                description = "Port to proxy to.";
                            };
                            host = lib.mkOption {
                                type = lib.types.str;
                                default = "127.0.0.1";
                                description = "Address to proxy to: loopback for a service on this host, or a TechNet address for one on another host.";
                            };
                            domain = lib.mkOption {
                                type = lib.types.str;
                                default = "${name}.${hostName}.technet";
                                defaultText = lib.literalExpression ''"<name>.<host>.technet"'';
                                description = "Domain the vhost answers to.";
                            };
                            forceSSL = lib.mkOption {
                                type = lib.types.bool;
                                default = false;
                                description = "Redirect plain http to https rather than answering both.";
                            };
                            proxyHeaders = lib.mkOption {
                                type = lib.types.bool;
                                default = true;
                                description = ''
                                    Send nginx's recommended proxy headers. Off for an upstream that checks Host against its own loopback address, as
                                    Syncthing's GUI does.
                                '';
                            };
                            authelia = lib.mkEnableOption "Authelia sign-in in front of this vhost; off for endpoints apps call directly";
                            extraConfig = lib.mkOption {
                                type = lib.types.attrs;
                                default = { };
                                description = "Extra nginx virtualHost options.";
                            };
                        };
                    }
                )
            );
        };
    };

    config = lib.mkMerge [

        # Serving ####################################################################################################################################
        (lib.mkIf serving {
            services.nginx.enable = true;

            # Load-bearing: a restart on switch closes 443 long enough for a concurrent attic push to fail with ECONNREFUSED.
            services.nginx.enableReload = true;

            # gixy's advice fails the build. A module that sets its own skips replaces nixpkgs' defaults, so the ones needed here are named again.
            services.nginx.checkConfig.skips = [
                "try_files_is_evil_too" # Asks for open_file_cache, which only saves stat calls
                "proxy_buffering_off" # Streams and large uploads are passed through unbuffered on purpose
                "add_header_redefinition" # nixpkgs' Frigate vhost sets headers per location, which drops the inherited HSTS header there
            ];

            networking.firewall.allowedTCPPorts = [
                80
                443
            ];

            sops.secrets.https_certificate_key = {
                sopsFile = "${config.technet.security.sops.path}/nginx.yaml";
                owner = "nginx";
                group = "nginx";
            };
        })

        # Front ######################################################################################################################################
        (lib.mkIf cfg.enable {
            services.nginx = {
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
                    sslCertificate = cfg.certificate;
                    sslCertificateKey = config.sops.secrets.https_certificate_key.path;
                    extraConfig = "return 444;"; # Drops connections no other vhost claims without answering them
                };
            };
        })

        # Vhosts #####################################################################################################################################
        (lib.mkIf (cfg.vhosts != { }) {
            services.nginx.virtualHosts = lib.mapAttrs (
                _: vhost:
                {
                    serverName = vhost.domain;
                    addSSL = !vhost.forceSSL;
                    inherit (vhost) forceSSL;
                    sslCertificate = cfg.certificate;
                    sslCertificateKey = config.sops.secrets.https_certificate_key.path;
                    locations = {
                        "/" = {
                            proxyPass = "http://${vhost.host}:${toString vhost.port}";
                            proxyWebsockets = true;
                            recommendedProxySettings = vhost.proxyHeaders;
                            extraConfig = lib.optionalString vhost.authelia ''
                                auth_request /internal/authelia/authz;
                                auth_request_set $authelia_user $upstream_http_remote_user;
                                auth_request_set $authelia_groups $upstream_http_remote_groups;
                                auth_request_set $authelia_name $upstream_http_remote_name;
                                auth_request_set $authelia_email $upstream_http_remote_email;
                                auth_request_set $authelia_redirect $upstream_http_location;
                                proxy_set_header Remote-User $authelia_user;
                                proxy_set_header Remote-Groups $authelia_groups;
                                proxy_set_header Remote-Name $authelia_name;
                                proxy_set_header Remote-Email $authelia_email;
                                error_page 401 =302 $authelia_redirect;
                            '';
                        };
                        "= /internal/authelia/authz" = lib.mkIf vhost.authelia {
                            proxyPass = "${cfg.autheliaEndpoint}/api/authz/auth-request";
                            extraConfig = ''
                                internal;
                                # Only the connecting address, never the client's own X-Forwarded-For, so Authelia's sign-in limits count the real client
                                proxy_set_header X-Forwarded-For $remote_addr;
                                proxy_set_header X-Original-Method $request_method;
                                proxy_set_header X-Original-URL $scheme://$http_host$request_uri;
                                proxy_set_header Content-Length "";
                                proxy_set_header Connection "";
                                proxy_pass_request_body off;
                            '';
                        };
                    };
                }
                // vhost.extraConfig
            ) cfg.vhosts;
        })

        # Local Names ################################################################################################################################
        (lib.mkIf (cfg.localNames && cfg.vhosts != { }) {
            networking.hosts."127.0.0.1" = lib.mapAttrsToList (_: vhost: vhost.domain) cfg.vhosts;
        })

        # X-Nix Health Check #########################################################################################################################
        (lib.mkIf (cfg.enable && config.technet.services.xNix.agent.enable) {
            services.x-nix-agent.switchCommands.healthCommands.nginx =
                "systemctl is-active --quiet nginx.service";
        })
    ];
}
