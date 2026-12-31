# KeePassXC ##########################################################################################################################################
#
# Desktop KeePassXC client serving org.freedesktop.secrets (replacing gnome-keyring and kwallet) and feeding SSH keys into gcr-ssh-agent.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.core.keepassxc;

    # Holds KeePassXC's lock and socket, so the service and the launcher must agree on it.
    temporaryFolder = "/tmp";

    # Load-bearing: without the version KeePassXC migrates these settings as if they were from an old release.
    handOffSettings = pkgs.writeText "keepassxc-hand-off.ini" ''
        [General]
        ConfigVersion=2
        SingleInstance=true
    '';
in
{
    options.technet.apps.core.keepassxc.enable =
        lib.mkEnableOption "KeePassXC password manager as desktop Secret Service provider";

    config = lib.mkIf cfg.enable {
        technet.desktop.apps.keepassxc = {
            description = "KeePassXC password manager";
            command = "${pkgs.keepassxc}/bin/keepassxc";
            desktopFile = "${pkgs.keepassxc}/share/applications/org.keepassxc.KeePassXC.desktop";
            package = pkgs.keepassxc;
            socket = "${temporaryFolder}/keepassxc-$USER.socket";
            # Load-bearing: a second copy fails to get the secrets bus name and then turns the secret service off in the settings both share.
            connectRaises = true;
            launcherEnvironment = {
                TMPDIR = temporaryFolder;
                # Load-bearing: the user's own settings may have the single instance off, and the binary then starts a second copy.
                KPXC_CONFIG = "${handOffSettings}";
                KPXC_CONFIG_LOCAL = "${handOffSettings}";
            };
            printOptions = [
                "-h"
                "--help"
                "--help-all"
                "-v"
                "--version"
                "--debug-info"
            ];
            runningOptions = [ "--lock" ];
            separateOptions = [
                "--config"
                "--localconfig"
            ];
        };

        # Load-bearing: without its socket KeePassXC looks closed, so the next launch starts a second copy.
        systemd.tmpfiles.rules = [
            "x /tmp/keepassxc-beatlink.lock"
            "x /tmp/keepassxc-beatlink.socket"
        ];

        services.gnome.gnome-keyring.enable = lib.mkForce false;
        security.pam.services.login.kwallet.enable = false;

        home-manager.users.beatlink = {
            services.gnome-keyring.enable = lib.mkForce false;

            home.persistence."/Storage/Apps/Core/KeePassXC".directories = [
                ".config/keepassxc"
                # KeePassXC copies its old local settings from here once, when the file in .local/state is missing.
                ".cache/keepassxc"
                ".local/state/keepassxc"
                ".mozilla/native-messaging-hosts"
            ];

            systemd.user.services.keepassxc = {
                Unit = {
                    Wants = [ "gcr-ssh-agent.socket" ];
                    After = [ "gcr-ssh-agent.socket" ];
                };
                Service = {
                    Environment = "TMPDIR=${temporaryFolder}";
                    # The leading dash lets KeePassXC start when the settings cannot be changed.
                    ExecStartPre = "-${pkgs.python3}/bin/python3 -I ${./keepassxc/set_required_settings.py} %h/.config/keepassxc/keepassxc.ini";
                };
            };
        };
    };
}
