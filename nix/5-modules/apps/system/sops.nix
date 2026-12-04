# SOPS ###############################################################################################################################################
#
# Credential management scheme for TechNet's flake.
#

{
    config,
    lib,
    pkgs,
    ...
}:
{
    options.technet.apps.system.sops.enable =
        lib.mkEnableOption "SOPS, decrypting the flake's secrets with the host's SSH key";

    config = lib.mkIf config.technet.apps.system.sops.enable {
        sops.age.sshKeyPaths = [ "/persistent/etc/ssh/ssh_host_ed25519_key" ]; # The host key only survives the impermanence rollback under /persistent
        environment.systemPackages = with pkgs; [ sops ];
    };
}
