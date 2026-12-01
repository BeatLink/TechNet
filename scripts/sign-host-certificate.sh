#!/usr/bin/env bash
# Signs a certificate request with the TechNet root CA and writes the certificate beside it, as <request>.crt for a
# year. The CA key is piped from secrets/admin/ca.yaml straight into openssl and is never printed or written to disk.
#
# Usage, from the repository's root: scripts/sign-host-certificate.sh <request.csr>, such as secrets/3-laptop/https-certificate.csr

set -euo pipefail

request=${1:?usage: scripts/sign-host-certificate.sh <request.csr>}
ca=secrets/0-common/technet-root-ca.crt
ca_key=secrets/admin/ca.yaml
certificate=${request%.csr}.crt

if [ ! -f "$ca" ] || [ ! -f "$ca_key" ]; then
    echo "$ca or $ca_key is missing; run this from the repository's root" >&2
    exit 1
fi
if ! command -v openssl > /dev/null; then
    exec nix shell nixpkgs#openssl -c "$0" "$@"
fi

umask 022
trap 'rm -f "$certificate.new"' EXIT

sops decrypt --extract '["root_ca_key"]' "$ca_key" \
    | openssl x509 -req -in "$request" -CA "$ca" -CAkey /dev/stdin \
        -set_serial "0x$(openssl rand -hex 16)" -days 365 -sha384 -copy_extensions copy \
        -extfile <(printf '%s\n' \
            'basicConstraints=critical,CA:FALSE' \
            'keyUsage=critical,digitalSignature,keyEncipherment' \
            'extendedKeyUsage=serverAuth' \
            'subjectKeyIdentifier=hash' \
            'authorityKeyIdentifier=keyid') \
        -out "$certificate.new"

openssl verify -x509_strict -CAfile "$ca" "$certificate.new"
mv "$certificate.new" "$certificate"
openssl x509 -in "$certificate" -noout -subject -enddate -ext subjectAltName
