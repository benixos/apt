#!/usr/bin/env bash
# Build the benixos-archive-keyring package: the public keys and the apt sources files.
#
#   build-keyring-deb.sh --stable-key FILE [--beta-key FILE] --version V --out DIR
#                        [--uri https://apt.benixos.com] [--min-days 30]
#
# Keys are public keys exported in binary form (gpg --export). A key file holds the
# suite's active key and, optionally, a cold STANDBY key (so a lost token can be
# replaced without a manual re-trust). The stable source is enabled; the beta source
# ships disabled. --beta-key may be left out until a beta key exists.
#
# Refused: a secret key; a key that is expired, not Ed25519 v4, cannot sign, or has no
# expiry (tools/check-key.sh); the same key in both suites' files.
# Each source trusts only its own suite's file (Signed-By names exactly one file), so
# a beta key cannot vouch for stable.
set -euo pipefail
. "$(dirname "$0")/lib.sh"

STABLE=""; BETA=""; VERSION=""; OUT=""; URI="https://apt.benixos.com"; MIN_DAYS=30
while [ $# -gt 0 ]; do
  case "$1" in
    --stable-key) STABLE="${2:?}"; shift 2 ;;
    --beta-key)   BETA="${2:?}"; shift 2 ;;
    --version)    VERSION="${2:?}"; shift 2 ;;
    --out)        OUT="${2:?}"; shift 2 ;;
    --uri)        URI="${2:?}"; shift 2 ;;
    --min-days)   MIN_DAYS="${2:?}"; shift 2 ;;
    *) die "unknown option: $1" ;;
  esac
done
[ -f "$STABLE" ] && [ -n "$VERSION" ] && [ -n "$OUT" ] || die "usage: build-keyring-deb.sh --stable-key F [--beta-key F] --version V --out DIR"
need dpkg-deb; need gpg
HERE="$(dirname "$0")"

FILES=("$STABLE"); [ -n "$BETA" ] && FILES+=("$BETA")
"$HERE/check-key.sh" --min-days "$MIN_DAYS" "${FILES[@]}" >/dev/null
fprs() { gpg --show-keys --with-colons "$1" 2>/dev/null | awk -F: '/^fpr:/ && !s[$10]++ {print $10}'; }
if [ -n "$BETA" ]; then
  common="$(comm -12 <(fprs "$STABLE" | sort) <(fprs "$BETA" | sort))"
  [ -z "$common" ] || die "the same key appears in the stable and beta files: $common"
fi

STAGE="$(mktemp -d)"; trap 'rm -rf "$STAGE"' EXIT
P="$STAGE/benixos-archive-keyring_${VERSION}_all"
mkdir -p "$P/DEBIAN" "$P/usr/share/keyrings" "$P/etc/apt/sources.list.d"
install -m 0644 "$STABLE" "$P/usr/share/keyrings/benixos-stable.pgp"
[ -n "$BETA" ] && install -m 0644 "$BETA" "$P/usr/share/keyrings/benixos-beta.pgp"

write_source() {  # suite enabled
  { [ "$2" = no ] && echo "Enabled: no"
    cat <<EOF
Types: deb
URIs: $URI
Suites: $1
Components: main
Architectures: amd64
Signed-By: /usr/share/keyrings/benixos-$1.pgp
EOF
  } > "$P/etc/apt/sources.list.d/benixos-$1.sources"
  chmod 0644 "$P/etc/apt/sources.list.d/benixos-$1.sources"
}
write_source stable yes
[ -n "$BETA" ] && write_source beta no
ls "$P/etc/apt/sources.list.d" | sed 's#^#/etc/apt/sources.list.d/#' > "$P/DEBIAN/conffiles"

if [ -n "$BETA" ]; then DESC_BETA="The beta suite is installed disabled."; else DESC_BETA="There is no beta suite yet."; fi
cat > "$P/DEBIAN/control" <<EOF
Package: benixos-archive-keyring
Version: $VERSION
Section: misc
Priority: optional
Architecture: all
Maintainer: BenixOS Packaging <noreply@benixos.com>
Homepage: https://github.com/benixos/apt
Description: BenixOS package repository signing keys
 The public signing keys of the BenixOS package repository, and the apt
 sources entries that use them. Each suite trusts only its own key file.
 $DESC_BETA
EOF

mkdir -p "$OUT"
dpkg-deb --root-owner-group -Zxz --build "$P" "$OUT/benixos-archive-keyring_${VERSION}_all.deb" >/dev/null
echo "built $OUT/benixos-archive-keyring_${VERSION}_all.deb"
