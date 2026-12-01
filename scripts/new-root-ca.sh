#!/usr/bin/env bash
# Makes a new TechNet root CA from scratch: its key in secrets/admin/ca.yaml as root_ca_key, readable by the user's
# key only, and its certificate in secrets/0-common/technet-root-ca.crt. The key is never printed or written to disk
# unencrypted. Replacing a root in use takes the steps in docs/certificates.md; this refuses to overwrite one.
#
# Usage, from the repository's root: scripts/new-root-ca.sh [--years <n, default 10>] [--name <common name>]

set -euo pipefail

years=10
name="TechNet Root CA $(date +%Y)"
while [ $# -gt 0 ]; do
    case $1 in
        --years) years=${2:?--years needs a number}; shift 2 ;;
        --name) name=${2:?--name needs a value}; shift 2 ;;
        *) echo "usage: scripts/new-root-ca.sh [--years <n>] [--name <common name>]" >&2; exit 1 ;;
    esac
done

certificate=secrets/0-common/technet-root-ca.crt
keys=secrets/admin/ca.yaml

if [ ! -d secrets/admin ] || [ ! -d secrets/0-common ]; then
    echo "secrets/admin or secrets/0-common is missing; run this from the repository's root" >&2
    exit 1
fi
for existing in "$certificate" "$keys"; do
    if [ -e "$existing" ]; then
        echo "$existing already exists; follow \"Replacing the root\" in docs/certificates.md before making a new one" >&2
        exit 1
    fi
done
if ! command -v openssl > /dev/null; then
    exec nix shell nixpkgs#openssl -c "$0" --years "$years" --name "$name"
fi

umask 077
trap 'rm -f "$keys.new" "$certificate.new"' EXIT

key=$(openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-384)

# pathlen:0 and the name constraints confine a leaked key to .technet names and the fleet's own addresses
openssl req -x509 -new -key /dev/stdin -sha384 -days $((years * 365)) -set_serial "0x$(openssl rand -hex 16)" \
    -out "$certificate.new" -config <(printf '%s\n' \
        '[req]' \
        'prompt = no' \
        'distinguished_name = subject' \
        'x509_extensions = root' \
        '[subject]' \
        'C = JM' \
        'ST = Kingston' \
        'O = TechNet' \
        "CN = $name" \
        '[root]' \
        'basicConstraints = critical,CA:TRUE,pathlen:0' \
        'keyUsage = critical,keyCertSign,cRLSign' \
        'subjectKeyIdentifier = hash' \
        'nameConstraints = critical,permitted;DNS:technet,permitted;IP:10.100.100.0/255.255.255.0,permitted;IP:192.168.0.0/255.255.255.0') \
    <<< "$key"

# Encrypted for the recipients .sops.yaml gives secrets/admin, which needs only their public keys.
{ echo "root_ca_key: |"; sed 's/^/    /' <<< "$key"; } \
    | sops encrypt --filename-override "$keys" --input-type yaml --output-type yaml /dev/stdin > "$keys.new"
unset key

mv "$keys.new" "$keys"
mv "$certificate.new" "$certificate"
chmod 644 "$keys" "$certificate"
openssl x509 -in "$certificate" -noout -subject -enddate -fingerprint -sha256
