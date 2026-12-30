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
            socket = "\${TMPDIR:-/tmp}/keepassxc-$USER.socket";
            # Load-bearing: a second copy fails to get the secrets bus name and then turns the secret service off in the settings both share.
            connectRaises = true;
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
                # The leading dash lets KeePassXC start when the settings cannot be changed.
                Service.ExecStartPre = "-${pkgs.python3}/bin/python3 -I ${./keepassxc/enable_secret_service.py} %h/.config/keepassxc/keepassxc.ini";
            };
        };
    };
}
