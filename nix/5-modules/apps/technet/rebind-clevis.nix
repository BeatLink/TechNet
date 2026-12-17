# Rebind Clevis Fleet ################################################################################################################################
#
# rebind-clevis-fleet: renews the clevis bindings of every host that unlocks through clevis, piping each one's passphrase into its own rebind-clevis.
#

{
    config,
    lib,
    pkgs,
    inputs,
    ...
}:
let
    cfg = config.technet.apps.technet.rebindClevis;

    clevisHosts = lib.attrNames (
        lib.filterAttrs (
            _: system: system.config.technet.security.clevis.enable
        ) inputs.self.nixosConfigurations
    );
    hostList = lib.concatStringsSep " " clevisHosts;
in
{
    options.technet.apps.technet.rebindClevis.enable =
        lib.mkEnableOption "rebind-clevis-fleet operator CLI for renewing fleet Clevis bindings";

    config = lib.mkIf cfg.enable {
        environment.systemPackages = [
            (pkgs.writeShellApplication {
                name = "rebind-clevis-fleet";
                runtimeInputs = [
                    pkgs.openssh
                    pkgs.sops
                ];
                text = ''
                    set -euo pipefail
                    hosts="${hostList}"

                    if [ "$#" -eq 0 ]; then
                        echo "Usage: rebind-clevis-fleet <${lib.concatStringsSep "|" clevisHosts}>..." >&2
                        exit 2
                    fi

                    for host in "$@"; do
                        case " $hosts " in
                            *" $host "*) ;;
                            *)
                                echo "rebind-clevis-fleet: $host has no clevis bindings; choose from $hosts" >&2
                                exit 2
                                ;;
                        esac
                    done

                    if [ ! -f .sops.yaml ] || [ ! -f secrets/admin/nixtool.yaml ]; then
                        echo "rebind-clevis-fleet: run this from the root of the TechNet checkout" >&2
                        exit 1
                    fi

                    tang_was_running=true
                    if ! systemctl is-active -q tangd.socket; then
                        tang_was_running=false
                        sudo -n systemctl start tangd.socket
                        echo "rebind-clevis-fleet: started tang for this run"
                    fi

                    stop_tang() {
                        if [ "$tang_was_running" = false ]; then
                            sudo -n systemctl stop tangd.socket
                            echo "rebind-clevis-fleet: stopped tang again"
                        fi
                    }
                    trap stop_tang EXIT

                    for host in "$@"; do
                        name="''${host,,}"
                        echo "rebind-clevis-fleet: rebinding $host"
                        sops --decrypt --extract "[\"''${name}_encryption_key\"]" secrets/admin/nixtool.yaml \
                            | ssh -o BatchMode=yes "$name.technet" sudo -n env PATH=/run/wrappers/bin:/run/current-system/sw/bin rebind-clevis
                    done
                '';
            })
        ];
    };
}
