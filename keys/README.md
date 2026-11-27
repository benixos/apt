# Public keys

This directory will hold the **public** signing keys, one file per suite, in binary OpenPGP form:

- `benixos-stable.pgp`
- `benixos-beta.pgp`

They are copied to `https://apt.benixos.com/keys/` when the site is published. The fingerprints are also published in the README and as a signed git tag, so a key can be checked in more than one place. No key exists yet.

Never put a secret key here. `tools/hygiene-check.sh` and `tools/build-keyring-deb.sh` both refuse one.
