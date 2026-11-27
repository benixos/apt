#!/usr/bin/env bash
# Build the benixos-archive-keyring package: the two public keys and the apt sources files.
#
#   build-keyring-deb.sh --stable-key FILE --beta-key FILE --version 1 --out DIR [--uri https://apt.benixos.com]
#
# Keys are the public keys exported in binary form (gpg --export). The stable
# source is enabled; the beta source ships disabled. Each source trusts only its
# own suite's key (Signed-By names exactly one file), so a beta key cannot vouch for stable.
set -euo pipefail
. "$(dirname "$0")/lib.sh"

STABLE=""; BETA=""; VERSION=""; OUT=""; URI="https://apt.benixos.com"
while [ $# -gt 0 ]; do
  case "$1" in
    --stable-key) STABLE="${2:?}"; shift 2 ;;
    --beta-key)   BETA="${2:?}"; shift 2 ;;
    --version)    VERSION="${2:?}"; shift 2 ;;
    --out)        OUT="${2:?}"; shift 2 ;;
    --uri)        URI="${2:?}"; shift 2 ;;
    *) die "unknown option: $1" ;;
  esac
done
[ -f "$STABLE" ] && [ -f "$BETA" ] && [ -n "$VERSION" ] && [ -n "$OUT" ] || die "usage: build-keyring-deb.sh --stable-key F --beta-key F --version V --out DIR"
need dpkg-deb; need gpg
for k in "$STABLE" "$BETA"; do
  n="$(gpg --show-keys --with-colons "$k" 2>/dev/null | grep -c '^pub:')" || true
  [ "$n" = 1 ] || die "$k must hold exactly one public key (found ${n:-0})"
  gpg --show-keys --with-colons "$k" 2>/dev/null | grep -q '^sec:' && die "$k contains a SECRET key; refusing"
done

STAGE="$(mktemp -d)"; trap 'rm -rf "$STAGE"' EXIT
P="$STAGE/benixos-archive-keyring_${VERSION}_all"
mkdir -p "$P/DEBIAN" "$P/usr/share/keyrings" "$P/etc/apt/sources.list.d"
install -m 0644 "$STABLE" "$P/usr/share/keyrings/benixos-stable.pgp"
install -m 0644 "$BETA"   "$P/usr/share/keyrings/benixos-beta.pgp"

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
write_source beta no

cat > "$P/DEBIAN/control" <<EOF
Package: benixos-archive-keyring
Version: $VERSION
Section: misc
Priority: optional
Architecture: all
Maintainer: BenixOS Packaging <noreply@benixos.com>
Homepage: https://github.com/benixos/apt
Description: BenixOS package repository signing keys
 The public keys for the stable and beta suites of the BenixOS package
 repository, and the apt sources entries that use them. Each suite trusts
 only its own key. The beta suite is installed disabled.
EOF
printf '%s\n' /etc/apt/sources.list.d/benixos-stable.sources /etc/apt/sources.list.d/benixos-beta.sources > "$P/DEBIAN/conffiles"

mkdir -p "$OUT"
dpkg-deb --root-owner-group -Zxz --build "$P" "$OUT/benixos-archive-keyring_${VERSION}_all.deb" >/dev/null
echo "built $OUT/benixos-archive-keyring_${VERSION}_all.deb"
