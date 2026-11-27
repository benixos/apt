#!/usr/bin/env bash
# Generate the apt index for one suite from the packages in pool/<suite>/.
#
#   build-tree.sh --suite stable --root TREE [--valid-days N] [--valid-until "RFC 2822 date"]
#
# Writes TREE/dists/<suite>/{Release, main/binary-amd64/Packages{,.gz,.xz}}.
# It does NOT sign. Signing is a separate step (sign-release.sh) done on the
# hardware token. Run this inside the tool image (needs GNU date and apt-ftparchive).
set -euo pipefail
. "$(dirname "$0")/lib.sh"

SUITE=""; ROOT=""; DAYS=""; UNTIL=""
while [ $# -gt 0 ]; do
  case "$1" in
    --suite)       SUITE="${2:?}"; shift 2 ;;
    --root)        ROOT="${2:?}"; shift 2 ;;
    --valid-days)  DAYS="${2:?}"; shift 2 ;;
    --valid-until) UNTIL="${2:?}"; shift 2 ;;
    *) die "unknown option: $1" ;;
  esac
done
[ -n "$SUITE" ] && [ -n "$ROOT" ] || die "usage: build-tree.sh --suite stable|beta --root TREE [--valid-days N]"
check_suite "$SUITE"
need apt-ftparchive; need gzip; need xz; need date

if [ -z "$UNTIL" ]; then
  DAYS="${DAYS:-$(default_valid_days "$SUITE")}"
  UNTIL="$(date -u -d "+${DAYS} days" '+%a, %d %b %Y %H:%M:%S UTC')"
fi

POOL="$ROOT/pool/$SUITE"
DIST="$ROOT/dists/$SUITE"
BIN="$DIST/main/binary-amd64"
mkdir -p "$POOL"
rm -rf "$DIST"
mkdir -p "$BIN"

# Packages: scan the suite's own pool, relative to the tree root so Filename: is relative.
( cd "$ROOT" && apt-ftparchive --arch amd64 packages "pool/$SUITE" ) > "$BIN/Packages"
gzip -9nc "$BIN/Packages" > "$BIN/Packages.gz"
xz -9ec  "$BIN/Packages" > "$BIN/Packages.xz"

# Release: written outside dists/ first so it does not list itself.
TMP="$(mktemp "$ROOT/.Release.XXXXXX")"
trap 'rm -f "$TMP"' EXIT
( cd "$ROOT" && apt-ftparchive \
    -o "APT::FTPArchive::Release::Origin=BenixOS" \
    -o "APT::FTPArchive::Release::Label=BenixOS" \
    -o "APT::FTPArchive::Release::Suite=$SUITE" \
    -o "APT::FTPArchive::Release::Codename=$SUITE" \
    -o "APT::FTPArchive::Release::Architectures=amd64" \
    -o "APT::FTPArchive::Release::Components=main" \
    -o "APT::FTPArchive::Release::Description=BenixOS packages for Ubuntu 26.04 ($SUITE)" \
    release "dists/$SUITE" ) > "$TMP"

# apt-ftparchive has no option that writes Valid-Until (it silently ignores one), so
# insert the field ourselves, right after Date and before the hash sections. This is
# what makes a stale index refuse to install: do not remove it.
awk -v until="$UNTIL" '{print} /^Date: /{print "Valid-Until: " until}' "$TMP" > "$TMP.v"
grep -q '^Valid-Until: ' "$TMP.v" || die "could not add Valid-Until (no Date line in Release)"
mv "$TMP.v" "$DIST/Release"
rm -f "$TMP"
trap - EXIT

echo "built dists/$SUITE (valid until: $UNTIL); $(grep -c '^Package:' "$BIN/Packages" || true) package(s)"
