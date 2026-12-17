# X-Books Desktop ####################################################################################################################################

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.core.xBooks;
in
{
    options.technet.apps.core.xBooks.enable = lib.mkEnableOption "X-Books desktop app";

    config = lib.mkIf cfg.enable {
        networking.firewall.allowedTCPPorts = [ 27811 ];
        networking.firewall.allowedUDPPorts = [ 27811 5353 ];

        home-manager.users.beatlink.home = {
            packages = [ inputs.x-books.packages.${pkgs.stdenv.hostPlatform.system}.desktop ];
            persistence."/Storage/Apps/Core/X-Books".directories = [ ".config/x-books" ];
        };
    };
}
