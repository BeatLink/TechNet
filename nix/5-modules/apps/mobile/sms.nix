# Mobile SMS (Chatty) ################################################################################################################################

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.mobile.sms;
in
{
    options.technet.apps.mobile.sms.enable = lib.mkEnableOption "Chatty SMS/MMS messaging client";

    config = lib.mkIf cfg.enable {
        nixpkgs.config.permittedInsecurePackages = [ "olm-3.2.16" ];
        environment.systemPackages = [ pkgs.chatty ];
    };
}
