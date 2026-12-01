#!/usr/bin/env bash
# Gives a host its HTTPS certificate: a key in secrets/<folder>/nginx.yaml as https_certificate_key, a request beside
# it, and the certificate signed by the TechNet root CA. A host that already has a key keeps it and only gets a new
# request and certificate. No key is printed or written to disk unencrypted.
#
# Usage, from the repository's root: scripts/new-host-certificate.sh <host> <secrets folder> [extra name...]
# such as odin 3-laptop, or heimdall 2-server IP:10.100.100.1

set -euo pipefail

usage="usage: scripts/new-host-certificate.sh <host> <secrets folder> [extra name such as IP:10.100.100.1 ...]"
host=${1:?$usage}
folder=${2:?$usage}
shift 2
keys="secrets/$folder/nginx.yaml"
request="secrets/$folder/https-certificate.csr"

if [ ! -d "secrets/$folder" ]; then
    echo "secrets/$folder does not exist; run this from the repository's root" >&2
    exit 1
fi
if ! command -v openssl > /dev/null; then
    exec nix shell nixpkgs#openssl -c "$0" "$host" "$folder" "$@"
fi

names="DNS:$host.technet,DNS:*.$host.technet"
for name in "$@"; do
    names="$names,$name"
done

# Writes a request for the host's names, signed by the private key on stdin.
write_request() {
    openssl req -new -key /dev/stdin -subj "/C=JM/ST=Kingston/O=TechNet/CN=$host.technet" \
        -addext "subjectAltName=$names" -out "$request"
}

umask 077
if [ -e "$keys" ]; then
    sops decrypt --extract '["https_certificate_key"]' "$keys" | write_request
else
    trap 'rm -f "$keys.new"' EXIT
    key=$(openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256)
    write_request <<< "$key"
    # Encrypted for the recipients .sops.yaml gives the folder, which needs only their public keys.
    { echo "https_certificate_key: |"; sed 's/^/    /' <<< "$key"; } \
        | sops encrypt --filename-override "$keys" --input-type yaml --output-type yaml /dev/stdin > "$keys.new"
    unset key
    mv "$keys.new" "$keys"
    chmod 644 "$keys"
fi
chmod 644 "$request"

scripts/sign-host-certificate.sh "$request"
