# Changelog

All notable changes to this repository. The packages themselves carry their own changelogs.

## Unreleased

- Site page lists both published packages and says plainly that benixos-node needs private images and is built from source that is not yet public.

- Site page now states the first key and package (early, not announced) instead of "not yet populated".

- Initial tooling: promote, build the index, sign, verify, publish to Pages, live check, keyring package builder, hygiene gate.
- End-to-end test against the Ubuntu 26.04 `apt` with throwaway keys, including refusal cases.
- Key handling after a security review: `check-key.sh`; keyring files may hold an active key and a standby; the keyring builder refuses expired, non-Ed25519, non-signing or never-expiring keys and the same key in both suites; `beta` may be left out; `sign-release.sh` takes up to two keys for rotation; `live-check` also warns before a key expires.
- Tests record two apt behaviours seen on apt 3.2.1: an index signed by two keys is accepted if either is trusted, and a Suite mismatch is only a warning.
- First `stable` signing key generated on a hardware token (2026-11-30) and its public half added as `keys/benixos-stable.pgp`; a signing test on a scratch tree verified with `verify_tree.py`. No standby key, no `beta` key and no packages yet.
- `docs/KEY-CEREMONY.md` corrected after the first real run (Linux steps, touch-policy timeout, revocation backup).
