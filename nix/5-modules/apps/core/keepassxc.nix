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
            # Load-bearing: KeePassXC's own check for a running copy gives up after 200ms and a second copy fights it for the secrets bus name.
            socket = "\${TMPDIR:-/tmp}/keepassxc-$USER.socket";
        };

        services.gnome.gnome-keyring.enable = lib.mkForce false;
        security.pam.services.login.kwallet.enable = false;

        home-manager.users.beatlink = {
            services.gnome-keyring.enable = lib.mkForce false;

            home = {
                packages = [ pkgs.keepassxc ];
                persistence."/Storage/Apps/Core/KeePassXC".directories = [
                    ".config/keepassxc"
                    ".cache/keepassxc"
                    ".mozilla/native-messaging-hosts"
                ];
            };

            systemd.user.services.keepassxc.Unit = {
                Wants = [ "gcr-ssh-agent.socket" ];
                After = [ "gcr-ssh-agent.socket" ];
            };
        };
    };
}
