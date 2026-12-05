{
    technet.security.sops.directory = "2-server";
    technet.services.waypipe.server.enable = true;

    imports = [
        ./1-system
        ./3-services
        ./4-apps
    ];
}
