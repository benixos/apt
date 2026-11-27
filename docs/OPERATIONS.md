# Publishing a release

This is the procedure for the release owner. All of it can be done without any private access except obtaining the `.deb` files and holding the signing token.

You need: Docker, `git`, the hardware token with the suite's key, and a clone of this repository. Work in a scratch tree directory that is **not** inside the repository.

## One-time setup

1. Create the keys (see [KEY-CEREMONY.md](KEY-CEREMONY.md)). Commit the two **public** keys to `keys/`.
2. Build and promote `benixos-archive-keyring` first (below), so users can install the keys as a package.
3. Publish the fingerprints in the README and as a signed git tag, then on the site. Two independent places, so a user can compare them.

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

# 3. Sign, on the machine with the token. gpg asks for the PIN.
tools/sign-release.sh --suite stable --root "$TREE" --key <FULL-FINGERPRINT>

# 4. Verify, including both signatures, against the committed public key.
docker run --rm -v "$PWD":/src:ro -v "$TREE":/tree benixos-apt-tools \
  python3 /src/tools/verify_tree.py --root /tree --suite stable --keyring /src/keys/benixos-stable.pgp

# 5. Dry run, then publish. It refuses to continue if the hygiene check fails.
tools/publish-pages.sh --tree "$TREE"
tools/publish-pages.sh --tree "$TREE" --push
```

## Keeping a suite alive

Every index expires. Re-sign before it does: repeat steps 2 to 5 with no new packages. The scheduled workflow `live-check` fails when a published suite has fewer than 14 days left, which sends a notification. Treat that as a deadline.

## If something is wrong

- **A bad package was published:** do not replace the file. Publish a fixed version with a higher version number. If it is dangerous, remove it from the pool, rebuild, re-sign and publish, and say so in the changelog.
- **A key may be exposed:** follow the rotation section of [KEY-CEREMONY.md](KEY-CEREMONY.md). Tell users how to move to the new key.
- **The published branch looks wrong:** `publish-pages.sh --push` replaces the whole branch, so publishing the previous tree again restores it.
