# Rebind Clevis ######################################################################################################################################

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.technet.rebindClevis;
in
{
    options.technet.apps.technet.rebindClevis.enable =
        lib.mkEnableOption "rebind-clevis operator CLI for renewing fleet Clevis bindings";

    config = lib.mkIf cfg.enable {
        environment.systemPackages = [
            (pkgs.writeShellApplication {
                name = "rebind-clevis";
                runtimeInputs = [
                    pkgs.openssh
                    pkgs.sops
                ];
                text = ''
                    set -euo pipefail

                    if [ "$#" -eq 0 ]; then
                        echo "Usage: rebind-clevis <Heimdall|Ragnarok|Thor>..." >&2
                        exit 2
                    fi

                    for host in "$@"; do
                        case "$host" in
                            Heimdall | Ragnarok | Thor) ;;
                            *)
                                echo "rebind-clevis: $host has no clevis bindings; choose from Heimdall, Ragnarok and Thor" >&2
                                exit 2
                                ;;
                        esac
                    done

                    if [ ! -f .sops.yaml ] || [ ! -f secrets/admin/nixtool.yaml ]; then
                        echo "rebind-clevis: run this from the root of the TechNet checkout" >&2
                        exit 1
                    fi

                    tang_was_running=true
                    if ! systemctl is-active -q tangd.socket; then
                        tang_was_running=false
                        sudo -n systemctl start tangd.socket
                        echo "rebind-clevis: started tang for this run"
                    fi

                    stop_tang() {
                        if [ "$tang_was_running" = false ]; then
                            sudo -n systemctl stop tangd.socket
                            echo "rebind-clevis: stopped tang again"
                        fi
                    }
                    trap stop_tang EXIT

                    for host in "$@"; do
                        name="''${host,,}"
                        echo "rebind-clevis: rebinding $host"
                        sops --decrypt --extract "[\"''${name}_encryption_key\"]" secrets/admin/nixtool.yaml \
                            | ssh -o BatchMode=yes "$name.technet" sudo -n env PATH=/run/wrappers/bin:/run/current-system/sw/bin rebind-clevis
                    done
                '';
            })
        ];
    };
}
