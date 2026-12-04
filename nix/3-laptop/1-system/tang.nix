{ config, ... }:
{
    technet.security.tang.server = {
        enable = true;
        sopsFile = "${config.technet.security.sops.path}/tang.yaml";
    };
}
