# Certificates #######################################################################################################################################
#
# Trusts the TechNet root CA so the fleet's internal services and websites validate without a per-host exception.
#

{ config, lib, ... }:
{
    options.technet.security.certs.enable = lib.mkEnableOption "trusting the TechNet root CA";

    config = lib.mkIf config.technet.security.certs.enable {
        security.pki.certificateFiles = [
            "${config.technet.security.sops.commonPath}/technet-root-ca.crt"
        ];
    };
}
