# NixTool ############################################################################################################################################
#
# The machine that drives installs needs every host's install credentials. nixtool decrypts them itself with the user's own age key, so no host key can
# read them: every one lives in secrets/admin/nixtool.yaml, named <host>_encryption_key, <host>_ssh_host_key and <host>_ssh_initrd_key.
#

{ config, lib, ... }:
let
    cfg = config.technet.apps.system.nixtool;

    adminSecret = key: {
        file = "secrets/admin/nixtool.yaml";
        inherit key;
    };

    installSecrets = name: {
        ENCRYPTION_KEY = adminSecret "${lib.toLower name}_encryption_key";
        SSH_HOST_KEY = adminSecret "${lib.toLower name}_ssh_host_key";
        SSH_INITRD_KEY = adminSecret "${lib.toLower name}_ssh_initrd_key";
    };
in
{
    options.technet.apps.system.nixtool = {
        enable = lib.mkEnableOption "nixtool with the TechNet hosts and their install credentials";

        hosts = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            description = "Hosts nixtool installs, each with all three of its install credentials in secrets/admin/nixtool.yaml.";
        };

        flakePath = lib.mkOption {
            type = lib.types.str;
            default = "/Storage/Files/13-Tech/TechNet/Flake";
            description = "Checkout of this flake that nixtool builds from.";
        };

        user = lib.mkOption {
            type = lib.types.str;
            default = "beatlink";
            description = "User whose age key decrypts the install credentials.";
        };

        values = lib.mkOption {
            type = lib.types.attrsOf lib.types.str;
            default = { };
            description = "Extra values passed through to nixtool's scripts.";
        };
    };

    config = lib.mkIf cfg.enable {
        programs.nixtool = {
            enable = true;
            inherit (cfg) flakePath user values;
            hosts = lib.genAttrs cfg.hosts (name: "${lib.toLower name}.technet");
            # No SSH_PASSWORD: it is whatever the target's live installer was given that boot, so install-nixos prompts for it
            hostSopsValues = lib.genAttrs cfg.hosts installSecrets;
        };
    };
}
