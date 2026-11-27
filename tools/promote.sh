#!/usr/bin/env bash
# Promote .deb files into the public pool of one suite. This is the only way a
# package reaches the public tree; nothing is published unless it is promoted here.
#
#   promote.sh --suite stable --root TREE --confirm publish-binaries-of-private-source FILE.deb...
#
# Rules enforced:
#   * the confirmation text must be typed exactly (the packages may be built from private source)
#   * package name starts with "benixos-"; architecture is amd64 or all
#   * a published version is immutable: the same file name with different content is refused
set -euo pipefail
. "$(dirname "$0")/lib.sh"

SUITE=""; ROOT=""; CONFIRM=""; FILES=()
while [ $# -gt 0 ]; do
  case "$1" in
    --suite)   SUITE="${2:?}"; shift 2 ;;
    --root)    ROOT="${2:?}"; shift 2 ;;
    --confirm) CONFIRM="${2-}"; shift 2 ;;
    --*)       die "unknown option: $1" ;;
    *)         FILES+=("$1"); shift ;;
  esac
done
[ -n "$SUITE" ] && [ -n "$ROOT" ] && [ "${#FILES[@]}" -gt 0 ] || die "usage: promote.sh --suite S --root TREE --confirm TEXT FILE.deb..."
check_suite "$SUITE"; need dpkg-deb; need sha256sum
[ "$CONFIRM" = "$CONFIRM_TEXT" ] || die "refusing: pass --confirm $CONFIRM_TEXT to promote packages into the public tree"

for f in "${FILES[@]}"; do
  [ -f "$f" ] || die "not a file: $f"
  pkg="$(dpkg-deb -f "$f" Package)"; ver="$(dpkg-deb -f "$f" Version)"; arch="$(dpkg-deb -f "$f" Architecture)"
  case "$pkg" in benixos-*) ;; *) die "$f: package name '$pkg' does not start with 'benixos-'" ;; esac
  case "$arch" in amd64|all) ;; *) die "$f: architecture '$arch' is not amd64 or all" ;; esac
  case "$pkg$ver$arch" in *[!A-Za-z0-9.+~:_-]*) die "$f: unexpected characters in package metadata" ;; esac
  fname="${pkg}_${ver//:/%3a}_${arch}.deb"
  dest="$ROOT/pool/$SUITE/${pkg:0:1}/$pkg/$fname"
  new="$(sha256sum "$f" | cut -d' ' -f1)"
  if [ -e "$dest" ]; then
    old="$(sha256sum "$dest" | cut -d' ' -f1)"
    [ "$old" = "$new" ] && { echo "already promoted, identical: $fname"; continue; }
    die "$fname is already published with different content; bump the version instead"
  fi
  mkdir -p "$(dirname "$dest")"
  cp "$f" "$dest"
  chmod 0644 "$dest"
  echo "promoted $fname -> pool/$SUITE/${pkg:0:1}/$pkg/  (sha256 $new)"
done
