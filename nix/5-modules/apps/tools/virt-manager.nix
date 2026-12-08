# Virt-Manager #######################################################################################################################################

{ config, lib, ... }:
let
    cfg = config.technet.apps.tools.virtManager;
in
{
    options.technet.apps.tools.virtManager.enable =
        lib.mkEnableOption "libvirtd and virt-manager VM host";

    config = lib.mkIf cfg.enable {
        virtualisation.libvirtd.enable = true;
        programs.virt-manager.enable = true;

        environment.persistence = {
            "/Storage/Apps/System/LibVirt".directories = [
                {
                    directory = "/etc/libvirt";
                    user = "root";
                    group = "root";
                    mode = "u=rwx,g=rwx,o=";
                }
                {
                    directory = "/var/lib/libvirt/";
                    user = "root";
                    group = "root";
                    mode = "u=rwx,g=rwx,o=";
                }
            ];
            # libvirt's secrets key is encrypted to this host key; a root wipe without it leaves libvirtd failing at CREDENTIALS
            "/persistent".files = [ "/var/lib/systemd/credential.secret" ];
        };

        home-manager.users.beatlink = {
            home.persistence."/Storage/Apps/System/Virt-Manager".directories = [
                ".config/virt-manager"
                ".local/share/virt-manager"
            ];
            dconf = {
                enable = true;
                settings."org/virt-manager/virt-manager/connections" = {
                    autoconnect = [ "qemu:///system" ];
                    uris = [ "qemu:///system" ];
                };
            };
        };
    };
}
