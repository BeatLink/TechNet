# BeatLink
#
# Configures my user account
#

{
    config,
    lib,
    ...
}:
let
    cfg = config.technet.users.beatlink;
in
{
    options.technet.users.beatlink = {
        enable = lib.mkEnableOption "the beatlink account and its Home Manager base";

        passwordSecret = {
            name = lib.mkOption {
                type = lib.types.str;
                default = "beatlink_hashed_password";
                description = "sops secret name containing beatlink's hashed password.";
            };

            sopsFile = lib.mkOption {
                type = lib.types.path;
                default = "${config.technet.security.sops.commonPath}/users.yaml";
                description = "sops file providing the hashed password secret.";
            };
        };
    };

    config = lib.mkIf cfg.enable {
        technet.filesystems.storage.xdgUser = "beatlink";
        technet.apps.shell.users = [ "beatlink" ];

        # Setup Linux User Account
        sops.secrets.${cfg.passwordSecret.name} = {
            sopsFile = cfg.passwordSecret.sopsFile;
            neededForUsers = true;
        };
        users = {
            groups."beatlink".gid = 999; # Creates group for my account
            users = {
                "beatlink" = {
                    # Creates my account
                    isNormalUser = true; # Real (non service) user
                    uid = 1000;
                    description = "BeatLink"; # Sets the name of the user
                    hashedPasswordFile = lib.mkDefault config.sops.secrets.${cfg.passwordSecret.name}.path; # Sets my password using sops
                    group = "beatlink"; # Adds me to my group
                    extraGroups = [
                        "wheel"
                        "libvirtd"
                        "borg"
                        "audio"
                        "pipewire"
                        "video"
                        "i2c"
                        "dialout"
                        # "video"
                    ]; # Allows using sudo, virt-manager, accessing borg repos, and serial consoles
                    openssh.authorizedKeys.keys = [
                        # Sets the SSH key for the user
                        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIM4GfJHxZu55mhQPpL1MqLCrS4ws/1ZUodC/QicApyGF beatlink@technet"
                    ];
                };
            };
        };

        # Allow Nix Package Management
        nix.settings.trusted-users = [ "beatlink" ];

        # Setup Home Manager
        home-manager.users.beatlink = {
            home = {
                username = "beatlink";
                homeDirectory = "/home/beatlink";
                stateVersion = "24.11"; # Dont change unless reinstalled.
                sessionVariables = {
                    EDITOR = "nano";
                };
            };
            systemd.user.startServices = "sd-switch";
            xdg = {
                enable = true; # Exports the XDG_*_HOME variables, which some apps need set before they leave the home root
                userDirs.setSessionVariables = false;
            };

            # The X11 compose cache, which falls back to ~/.compose-cache if this directory is missing
            home.sessionVariables.XCOMPOSECACHE = "/home/beatlink/.cache/X11/xcompose";
            systemd.user.tmpfiles.rules = [ "d %C/X11/xcompose - - - -" ];

        };
    };
}
