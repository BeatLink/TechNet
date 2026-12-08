# Secrets Paths ######################################################################################################################################

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.security.sops;
    ageKeyCommand = pkgs.writeShellScript "sops-age-key" "exec ${pkgs.libsecret}/bin/secret-tool lookup Title 'sops age key'";
in
{
    options.technet.security.sops = {
        # Renaming one means updating the matching path_regex in .sops.yaml
        directory = lib.mkOption {
            type = lib.types.str;
            example = "2-server";
            description = "This host's directory under secrets/, relative to the flake root.";
        };

        root = lib.mkOption {
            type = lib.types.path;
            readOnly = true;
            description = "Absolute path to the secrets tree, for the rare module that reads another host's file.";
        };

        path = lib.mkOption {
            type = lib.types.path;
            readOnly = true;
            description = "Absolute path to this host's secrets directory, for use as sopsFile.";
        };

        commonPath = lib.mkOption {
            type = lib.types.path;
            readOnly = true;
            description = "Absolute path to the fleet-wide secrets directory, decrypted by every host.";
        };

        secretServiceKey = {
            enable = lib.mkEnableOption "reading the user's SOPS age key from KeePassXC's Secret Service";

            user = lib.mkOption {
                type = lib.types.str;
                default = "beatlink";
                description = "User whose .config/sops/sopsrc is persisted.";
            };
        };
    };

    config = lib.mkMerge [
        {
            technet.security.sops = {
                root = "${inputs.self}/secrets";
                path = "${cfg.root}/${cfg.directory}";
                commonPath = "${cfg.root}/0-common";
            };
        }

        (lib.mkIf cfg.secretServiceKey.enable {
            # Login shells and the desktop session get it from here, user services from environment.d, which systemd --user reads before starting any.
            environment.sessionVariables.SOPS_AGE_KEY_CMD = ageKeyCommand;
            environment.etc."environment.d/60-sops-age-key.conf".text = ''
                SOPS_AGE_KEY_CMD=${ageKeyCommand}
            '';

            home-manager.users.${cfg.secretServiceKey.user}.home.persistence."/Storage/Apps/System/SOPS".files =
                [ ".config/sops/sopsrc" ];
        })
    ];
}
