# Laptop Configuration
#
# TODO: Add Notes
#

{
    technet.security.sops.directory = "5-phone";
    technet.services.waypipe.client.enable = true;
    technet.services.activitywatch = {
        monitor = true;
        transport = "rsync"; # Thor is not a Syncthing peer
        serverAddress = "heimdall.technet";
    };

    imports = [
        ./1-system
        ./2-users.nix
        ./3-apps
    ];
}
