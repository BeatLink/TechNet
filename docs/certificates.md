# Certificates

The fleet runs its own certificate authority. One root CA signs one HTTPS certificate per host, and every host
trusts the root through [`certificates.nix`](../nix/0-common/1-system/security/certificates.nix). Everything is
made by three scripts, run from the repository's root; no certificate tool is installed.

## Where things are

Every certificate file lives under `secrets/`, public or not.

| What | Path |
|------|------|
| Root certificate | `secrets/0-common/technet-root-ca.crt` |
| Root key | `root_ca_key` in `secrets/admin/ca.yaml`, encrypted to the user's key only |
| A host's certificate and request | `secrets/<folder>/https-certificate.crt` and `.csr` |
| A host's key | `https_certificate_key` in `secrets/<folder>/nginx.yaml` |

A host's certificate covers `<host>.technet` and `*.<host>.technet`. nginx finds it through
`technet.vhosts.certificate`, which defaults to the host's own file
([`vhosts.nix`](../nix/0-common/1-system/networking/vhosts.nix)).

## A certificate for a new host

```
scripts/new-host-certificate.sh <host> <secrets folder> [extra name...]
```

For example `odin 3-laptop`, or `heimdall 2-server IP:10.100.100.1` for a certificate that also answers by address.
It makes the key, encrypts it into the folder's `nginx.yaml`, writes the request and signs it. The folder needs its
`creation_rules` entry in `.sops.yaml` first, since that decides which host can read the key. Commit the three
files.

A host that already has a key keeps it: the script only writes a new request and certificate. Delete `nginx.yaml`
first to rotate the key as well, and do that whenever the host's disk or its sops key may have been read by
someone else.

## Renewing

Certificates last a year. `scripts/sign-host-certificate.sh secrets/<folder>/https-certificate.csr` signs the
existing request again; the key stays as it is. Heimdall has no request file yet, so its first renewal is
`scripts/new-host-certificate.sh heimdall 2-server IP:10.100.100.1`, which makes one from its existing key.

## A new root

```
scripts/new-root-ca.sh [--years <n, default 10>] [--name <common name>]
```

The script refuses to overwrite a root. What it makes, and why:

- **ECDSA P-384 key, SHA-384 signatures.** Every current browser, Android, OpenSSL and mbedTLS accepts it, and it is
  the strength CNSA 1.0 asks of a root. Ed25519 is left out because browsers do not accept it in TLS certificates.
  RSA would need 4096 bits for a comparable margin, with larger and slower handshakes.
- **Ten years.** A root has to outlive the certificates under it, and replacing one means touching every device.
  Host certificates stay at one year, well under the 825 days Apple allows for a private root.
- **`pathlen:0`.** The root signs host certificates directly and cannot create another CA.
- **Name constraints, critical.** The root is only valid for `.technet` names and the addresses in
  `10.100.100.0/24` and `192.168.0.0/24`. A stolen root key therefore cannot impersonate a public site to a device
  that trusts it. A client too old to understand the constraint rejects the root instead of ignoring the limit.
- **Key usage limited to signing certificates and revocation lists**, and a random 128-bit serial.

The signing script adds the matching limits to each host certificate: not a CA, server authentication only, and it
verifies the result against the root before keeping it, so a request for a name outside the constraints fails.

### Protecting the root key

The root key's only protection is the user's age key: its ciphertext is in a public repository. No host can decrypt
`secrets/admin/`, and the scripts pipe the key straight into `openssl` without writing it anywhere. Keep the age key
off the hosts' disks as far as possible, and treat a leak of the age key as a leak of the root.

The current root (`TechNet Root CA`, RSA 4096, made in XCA in February 2026, valid to 2036) has no name
constraints. Replacing it with one made by the script adds them.

### Replacing the root

1. Rename the old certificate to `secrets/0-common/technet-root-ca-previous.crt` and add it to
   `security.pki.certificateFiles` beside the new path, so both roots are trusted while hosts change over. Move
   `secrets/admin/ca.yaml` aside the same way.
2. Run `scripts/new-root-ca.sh`.
3. Re-issue every host's certificate with `scripts/new-host-certificate.sh`, then land and let the hosts switch.
4. Install the new root on the devices that are not Nix hosts and trust the root by hand, such as the Android
   phone.
5. Once every device trusts the new root, remove the previous certificate and its key.

There is no revocation list or OCSP: nothing in the fleet checks one. A host key that leaks is handled by rotating
that host's key and certificate; a root key that leaks is handled by replacing the root.
