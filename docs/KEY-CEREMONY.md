# Signing keys: procedure

> **Status: reviewed once, not yet performed.** A security review shaped this procedure. The command spellings come from tool documentation and have **not** been run against a real device: do a dry run on a spare or reset token first, and correct this page afterwards. No keys exist yet.

## Why this matters

An apt signing key is effectively root on every machine that installs packages from the repository, because package install scripts run as root. Whoever holds the key can run code as root on all of them. The keys are protected accordingly.

## Rules

1. **One primary key per suite** (`stable`, `beta`), not subkeys of one primary. apt trusts every key in the file a source names, and it only **warns** when an index names a different suite than the one requested (tested: `Conflicting distribution`). Separate keys, each trusted only by its own suite, are what stop one suite's index being accepted as the other's.
2. **Hardware token, generated on the token.** The private key never exists outside it. Automated builds never hold a `stable` or `beta` key.
3. **Algorithm:** Ed25519, OpenPGP v4, SHA-256 or stronger. apt on Ubuntu 26.04 (checked on apt 3.2.1) accepts Ed25519 under its current, next and future key policies. `tools/check-key.sh` enforces this and refuses a key that is expired, cannot sign, or has no expiry.
4. **Expiry:** 2 years. Users hold a static copy of the key, so an extended expiry must reach them in a keyring package update **before** the old date, or every index fails for every user. The daily `live-check` workflow warns 90 days ahead.
5. **`Valid-Until` on every index** (60 days for `stable`, 30 for `beta`) limits how long a stolen or stale index stays usable. Re-signing is routine work (see OPERATIONS.md).
6. **Keys are used only for signing `Release` files.** Never to sign git tags, mail or anything else.
7. **Each suite's sources entry names one key file**, installed under `/usr/share/keyrings/` by the `benixos-archive-keyring` package. Never `trusted.gpg.d`. A key file holds the suite's active key and, once it exists, a cold standby (below).

## One token now: what that means

A hardware token holds one OpenPGP signing key. So one token holds one suite's key.

- **`stable` first.** The first key is `stable`. **`beta` is not opened until its own token exists**, because a beta key is root on every machine that turns beta on, and keeping it as a software key on the same computer used for daily work would put it within reach of every program running as that user. Until then, test on an internal tree.
- **A second, cold token holds a standby `stable` key**, created independently on that token (an independent key, not a copy). It is stored apart and never plugged in for routine work. Its public key ships in the `stable` key file from the start, so apt already trusts it. If the active token is lost, sign with the standby and ship a keyring update that removes the lost key and adds a new standby. Without a standby, a lost token means a new key and a manual re-trust for every user.
- **A third token holds the `beta` key.** When it exists, ship a keyring update and open the suite. A lost beta key is replaced by a keyring update signed under `stable`; it needs no standby.
- **Do not announce the repository until the standby has shipped.** Until then, losing the token means starting again, which is acceptable only while there are no users.

## Ceremony (macOS)

Do this yourself, at the keyboard, with the token attached. **Close any programs or automated sessions that run as your user** while PINs are in play. Have offline media ready for the revocation certificate; it must not be in a folder that syncs to a cloud service.

```sh
brew install gnupg pinentry-mac

# ~/.gnupg/gpg-agent.conf
#   pinentry-program <output of: brew --prefix>/bin/pinentry-mac
#   no-allow-external-cache          # never offer to store the PIN in the Keychain
# ~/.gnupg/scdaemon.conf
#   disable-ccid                     # use macOS's smart-card service
#   pcsc-shared                      # coexist with ykman
gpgconf --kill all

# Enable only the OpenPGP application, and only over USB.
ykman config usb --enable OPENPGP
ykman config nfc --disable OPENPGP
ykman openpgp info                    # expect: no keys; if there are some, back up what you need, then: ykman openpgp reset

# Set both PINs. Interactive: never pass a PIN on the command line (shell history).
ykman openpgp access change-pin
ykman openpgp access change-admin-pin

# Generate the key on the card.
gpgconf --kill scdaemon
gpg --card-edit
#   admin
#   key-attr      -> ECC, Curve 25519 for all three slots
#   generate      -> make an off-card backup: NO; expiry: 2y; real name: the role (for example "BenixOS stable archive key"); no personal email
#   quit
gpgconf --kill scdaemon

# Require a touch for every signature. 'fixed' cannot be lowered without deleting the key.
ykman openpgp keys set-touch sig fixed
ykman openpgp keys set-touch dec on
ykman openpgp keys set-touch aut on

# Keep only the signing capability.
gpg --edit-key <FINGERPRINT>          # then: key 1, delkey, key 1, delkey (whichever subkeys exist), save

# Record the fingerprint (all 40 hex digits) and check the card.
gpg --fingerprint <FINGERPRINT>
gpg --card-status                     # the signature key must be the primary key

# Export ONLY the public key, in binary form, into this repository.
gpg --export --export-options export-minimal <FINGERPRINT> > keys/benixos-stable.pgp
tools/check-key.sh keys/benixos-stable.pgp      # public only, Ed25519 v4, can sign, has an expiry
gpg --show-keys keys/benixos-stable.pgp         # must show 'pub', never 'sec'

# Revocation certificate: generate it, store it offline in two places apart from the token.
gpg --output <offline-media>/stable.rev --generate-revocation <FINGERPRINT>
# gpg also writes a copy under ~/.gnupg/openpgp-revocs.d/: check that, then remove it.
tools/hygiene-check.sh
```

PIN rules:
- The PIN and the admin PIN are different values. Store the admin PIN offline, away from the token.
- Leave the reset code unset.
- Three wrong admin PINs leave only a reset, which deletes the keys. Losing the admin PIN is the same as losing the token.

Export as **binary** `.pgp`. The repository ignores `*.asc` and `*.gpg`, so an armored export would silently not be committed.

Test before trusting it: run `tools/sign-release.sh --key <FINGERPRINT>` on a scratch tree. It should ask for the PIN and a touch for each signature. Then run `tools/verify_tree.py --keyring keys/benixos-stable.pgp` on the result.

Attestation (`ykman openpgp keys attest`) is optional. Its certificate carries the device serial number, so keep it private.

## Publishing the fingerprints

Publish each fingerprint in at least two **independent** places. This repository, its tags and the Pages site all live in one GitHub account, so together they count as **one** place. Add a place controlled elsewhere: a DNS TXT record at the DNS host, or the key on a public key server. Users compare them before trusting a key.

## Rotation

1. Generate the new key on a token and publish its fingerprint in all places.
2. Ship the new public key in a keyring package update while the old key is still valid.
3. For the overlap, sign indexes with **both** keys: `tools/sign-release.sh --key <OLD> --key <NEW>`. apt accepts an index if **any** signature is by a trusted key (tested), so users on the old and new keyring both verify.
4. Remove the old key in a later keyring update.

apt does not check revocation. A short expiry and `Valid-Until` are the backstop. If a key may have been exposed, rotate at once and say so publicly.

## The same token for another role

A token can also hold a FIDO2 credential for another purpose. The applications are isolated: they have separate PINs, and a reset of one does not wipe the other. The risk is that losing the token loses both roles, and that someone runs the wrong reset. Label which command wipes what, and keep a spare for both roles.

## Checks this repository makes

- `tools/check-key.sh`: public only; Ed25519 v4; can sign; not expired or revoked; has an expiry; one or two keys per file.
- `tools/build-keyring-deb.sh`: runs `check-key.sh`, and refuses the same key in both suites.
- `tools/sign-release.sh`: needs a full fingerprint, never a name; at most two keys.
- `live-check` (daily): the published index verifies, has at least 14 days of validity, and every key has at least 90 days.
- `tools/hygiene-check.sh`: refuses private key material anywhere in the repository or the tree to publish.
