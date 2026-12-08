# Android Debug Bridge ###############################################################################################################################

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.tools.adb;
    adbKeySecret = config.sops.secrets.adb_private_key;
in
{
    options.technet.apps.tools.adb.enable =
        lib.mkEnableOption "Android Debug Bridge (adb) with sops-managed key";

    config = lib.mkIf cfg.enable {
        environment.systemPackages = [ pkgs.android-tools ];

        sops.secrets.adb_private_key = {
            sopsFile = "${config.technet.security.sops.path}/android-debug-bridge.yaml";
            owner = "beatlink";
        };

        home-manager.users.beatlink =
            { config, ... }:
            {
                home = {
                    persistence."/Storage/Apps/Tools/Android-Debug-Bridge".directories = [ ".android" ];
                    # adb makes a new, untrusted key whenever ~/.android/adbkey is missing, so the link must always be there.
                    file.".android/adbkey".source = config.lib.file.mkOutOfStoreSymlink adbKeySecret.path;
                };
            };
    };
}
