# Certificates #######################################################################################################################################
#
# Trusts the TechNet root CA so the fleet's internal services and websites validate without a per-host exception.
#

{
    security.pki.certificateFiles = [ ./technet-root-ca.crt ];
}
