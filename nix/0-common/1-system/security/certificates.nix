# Certificates #######################################################################################################################################
#
# Trusts the TechNet root CA so the fleet's internal services and websites validate without a per-host exception.
#

{ config, ... }:
{
    security.pki.certificateFiles = [ "${config.technet.secrets.commonPath}/technet-root-ca.crt" ];
}
