# WhatsApp ###########################################################################################################################################

{ config, lib, ... }:
let
    cfg = config.technet.apps.comms.whatsapp;
in
{
    options.technet.apps.comms.whatsapp.enable =
        lib.mkEnableOption "persisted WhatsApp desktop launcher shortcuts";

    config = lib.mkIf cfg.enable {
        home-manager.users.beatlink.home.persistence."/Storage/Apps/Comms/WhatsApp/".files = [
            ".local/share/applications/whatsapp-private.desktop"
            ".local/share/applications/whatsapp.desktop"
            ".local/share/icons/whatsapp.png"
        ];
    };
}
