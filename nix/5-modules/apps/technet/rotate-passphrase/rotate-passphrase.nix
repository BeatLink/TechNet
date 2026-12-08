# Rotate Passphrase ##################################################################################################################################

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.technet.rotatePassphrase;
in
{
    options.technet.apps.technet.rotatePassphrase.enable =
        lib.mkEnableOption "rotate-passphrase operator CLI for disk and borg passphrases";

    config = lib.mkIf cfg.enable {
        environment.systemPackages = [
            (pkgs.writeShellApplication {
                name = "rotate-passphrase";
                runtimeInputs = [
                    pkgs.age
                    pkgs.git
                    pkgs.keepassxc
                    pkgs.libsecret
                    pkgs.openssh
                    pkgs.python3
                    pkgs.sops
                    pkgs.whois
                ];
                text = ''exec python3 ${./rotate-passphrase.py} "$@"'';
            })
        ];
    };
}
