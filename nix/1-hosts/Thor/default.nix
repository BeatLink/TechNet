# Thor: the PinePhone

{
    imports = [
        ./identity.nix
        ../../0-common
        ../../5-phone
    ];

    networking.hostName = "Thor";

    technet.services.xNix.agent.enable = true;
    services.x-nix-agent.switchCommands = {
        healthCommands.phosh = "systemctl is-active --quiet phosh.service";
        postSwitch.phosh = "systemctl is-active -q phosh.service || systemctl restart phosh.service";
    };
    technet.services.xMonitor.agent.enable = true;
    technet.profiles.standard.enable = true;
    technet.profiles.desktop.enable = true;
    technet.networking.networkManager.enable = true;
    technet.hardware.systemdBoot.enable = true;
    nixpkgs.hostPlatform = "aarch64-linux";

}
