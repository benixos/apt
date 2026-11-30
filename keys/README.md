# Public keys

This directory will hold the **public** signing keys, one file per suite, in binary OpenPGP form:

- `benixos-stable.pgp`
- `benixos-beta.pgp`

They are copied to `https://apt.benixos.com/keys/` when the site is published. The fingerprints are also published in the README and as a signed git tag, so a key can be checked in more than one place. `benixos-stable.pgp` holds the first `stable` key (fingerprint below). **No standby key and no `beta` key exist yet.**

| File | Fingerprint | Created | Expires |
|---|---|---|---|
| `benixos-stable.pgp` | `E9B9 1D04 1B98 CA1D 8BCD  A5CF A89D A8D9 0D59 D85F` | 2026-11-30 | 2028-11-29 |

Generated on a hardware token (Ed25519, touch required for every signature). Check a copy against the fingerprint with `gpg --show-keys --with-fingerprint keys/benixos-stable.pgp`.

Never put a secret key here. `tools/hygiene-check.sh` and `tools/build-keyring-deb.sh` both refuse one.
