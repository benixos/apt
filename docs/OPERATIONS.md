# Publishing a release

This is the procedure for the release owner. All of it can be done without any private access except obtaining the `.deb` files and holding the signing token.

You need: Docker, `git`, the hardware token with the suite's key, and a clone of this repository. Work in a scratch tree directory that is **not** inside the repository.

## One-time setup

1. Create the `stable` key on the first token and, separately, a cold standby `stable` key on the second token ([KEY-CEREMONY.md](KEY-CEREMONY.md)). Put both public keys in one file, `keys/benixos-stable.pgp` (`cat active.pgp standby.pgp`), and run `tools/check-key.sh keys/benixos-stable.pgp`.
2. The `beta` suite is **not opened** until its own token and key exist. Until then publish only `stable`.
3. Build the keyring package and promote it first, so users can install the keys as a package:

   ```sh
   tools/build-keyring-deb.sh --stable-key keys/benixos-stable.pgp --version 1 --out "$DEBS"
   # later, when the beta key exists: add --beta-key keys/benixos-beta.pgp
   ```
4. Publish the fingerprints in at least two **independent** places: this repository's README, and a place controlled elsewhere (a DNS TXT record, or a public key server). The repository, its tags and the site count as one place.
5. Do not announce the repository until the standby key has shipped in the keyring.

## A release

Replace `stable` with `beta` for the beta suite. `TREE` is your scratch directory.

```sh
# 0. Start from the currently published tree, so existing packages stay.
git clone --branch gh-pages --depth 1 git@github.com:benixos/apt.git "$TREE"
rm -rf "$TREE/.git"

# 1. Promote the new package files. The confirmation is deliberate: the packages may be
#    built from source that is not public, and that is a decision, not a default.
make image
docker run --rm -v "$PWD":/src:ro -v "$TREE":/tree -v "$DEBS":/debs:ro benixos-apt-tools \
  /src/tools/promote.sh --suite stable --root /tree \
  --confirm publish-binaries-of-private-source /debs/benixos-example_1.0_amd64.deb

# 2. Build the index. Valid-Until defaults to 60 days (stable) or 30 (beta).
docker run --rm -v "$PWD":/src:ro -v "$TREE":/tree benixos-apt-tools \
  /src/tools/build-tree.sh --suite stable --root /tree

#    The container runs as root, so give the tree back to yourself before signing:
docker run --rm -v "$TREE":/tree --entrypoint chown benixos-apt-tools -R "$(id -u):$(id -g)" /tree
#    Sign from a shell with a normal umask (022): a restrictive umask makes the signed files unreadable once published.

# 3. Sign, on the machine with the token. gpg asks for the PIN and a touch for each signature.
tools/sign-release.sh --suite stable --root "$TREE" --key <FULL-FINGERPRINT>
#    During a key rotation, sign with both keys: --key <OLD> --key <NEW>

# 4. Verify, including both signatures, against the committed public key.
docker run --rm -v "$PWD":/src:ro -v "$TREE":/tree benixos-apt-tools \
  python3 /src/tools/verify_tree.py --root /tree --suite stable --keyring /src/keys/benixos-stable.pgp

# 5. Dry run, then publish. It refuses to continue if the hygiene check fails.
tools/publish-pages.sh --tree "$TREE"
tools/publish-pages.sh --tree "$TREE" --push
```

## Keeping a suite alive

Every index expires. Re-sign before it does: repeat steps 2 to 5 with no new packages. The scheduled workflow `live-check` fails when a published suite has fewer than 14 days left, or when a signing key has fewer than 90 days left, which sends a notification. Treat both as deadlines. A key expiry is extended in a **keyring package update**, shipped before the date.

## If something is wrong

- **A bad package was published:** do not replace the file. Publish a fixed version with a higher version number. If it is dangerous, remove it from the pool, rebuild, re-sign and publish, and say so in the changelog.
- **A key may be exposed:** follow the rotation section of [KEY-CEREMONY.md](KEY-CEREMONY.md). Tell users how to move to the new key.
- **The published branch looks wrong:** `publish-pages.sh --push` replaces the whole branch, so publishing the previous tree again restores it.
