# PinePhone Keyboard Layout ##########################################################################################################################

{
    config,
    lib,
    pkgs,
    ...
}:
{
    config = lib.mkIf config.technet.platforms.devices.pinephone.enable {
        services.xserver.xkb = {
            extraLayouts.pinephone = {
                description = "PinePhone keyboard case, Pine layer symbols";
                languages = [ "eng" ];
                symbolsFile = ./pinephone;
            };
            # mkForce because locale/keyboard sets `us` plainly for the whole network.
            layout = lib.mkForce "pinephone";
        };

        environment.systemPackages = with pkgs; [
            evtest
            libxkbcommon
            wev
        ];
    };
}
