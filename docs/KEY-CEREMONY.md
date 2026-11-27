# Signing keys: procedure

> **Draft.** No keys exist yet. This procedure has not been through a security review and must be before any key is created.

## Why this matters

An apt signing key is effectively root on every machine that installs packages from the repository, because package install scripts run as root. The key is protected accordingly.

## Rules

1. **One primary key per suite** (`stable`, `beta`). Not subkeys of one primary: apt trusts every key in the keyring a source names, so subkeys would not keep the suites apart.
2. **Hardware token only.** The private key is generated on the token or never leaves it. Automated builds never hold a `stable` or `beta` key.
3. **Algorithm:** Ed25519, OpenPGP v4 key, SHA-256 or stronger. apt on Ubuntu 26.04 (checked on apt 3.2.1) accepts Ed25519 under its current, next and future key policies (`APT::Key::Assert-Pubkey-Algo`). Avoid v6 keys until that has been checked.
4. **Expiry:** 2 years, extended from the token before it lapses. **`Valid-Until` on every index** (60 days for `stable`, 30 for `beta`) limits how long a stolen or stale index stays usable.
5. **Each suite's sources entry names only that suite's key** (`Signed-By` with one file). Keys are installed under `/usr/share/keyrings/` by the `benixos-archive-keyring` package. Never use `trusted.gpg.d`.

## Publishing the fingerprints

Publish each fingerprint in **at least two independent places**: this repository's README and a signed git tag, and the site. Users compare them before trusting a key.

## Rotation

1. Generate the new key on a token and publish its fingerprint in both places.
2. Ship the new public key in a keyring package update while the old key is still valid.
3. During an overlap, publish indexes signed with both keys.
4. Remove the old key in a later keyring update.

apt does not check key revocation, so a short expiry and `Valid-Until` are the backstop. Rotate at once, and say so publicly, if a key may have been exposed.

## Loss

If the token is lost, the suite cannot be re-signed. Keep a second token with the same key, created at the same time and stored separately, or accept that loss means a new key and a new keyring package for every user. Decide which before creating the key.

## Checks this repository makes

`tools/build-keyring-deb.sh` and `tools/hygiene-check.sh` refuse a file that contains a secret key. `tools/sign-release.sh` requires a full fingerprint, never a name.
