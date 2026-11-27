#!/usr/bin/env bash
# Check a PUBLISHED suite the way a client would see it, and warn before it expires.
#
#   check-live.sh --base https://apt.benixos.com --suite stable --keyring FILE [--min-days 14]
#
# Fetches InRelease, verifies it against the committed public key, and fails if the
# index expires within --min-days. Because the index carries a Valid-Until, a suite
# that nobody re-signs becomes unusable; this is the early warning.
set -euo pipefail
. "$(dirname "$0")/lib.sh"

BASE=""; SUITE=""; KEYRING=""; MIN=14
while [ $# -gt 0 ]; do
  case "$1" in
    --base)     BASE="${2:?}"; shift 2 ;;
    --suite)    SUITE="${2:?}"; shift 2 ;;
    --keyring)  KEYRING="${2:?}"; shift 2 ;;
    --min-days) MIN="${2:?}"; shift 2 ;;
    *) die "unknown option: $1" ;;
  esac
done
[ -n "$BASE" ] && [ -n "$SUITE" ] && [ -f "$KEYRING" ] || die "usage: check-live.sh --base URL --suite S --keyring FILE [--min-days N]"
check_suite "$SUITE"; need curl; need gpgv; need date

T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
curl -fsS --max-time 30 -o "$T/InRelease" "${BASE%/}/dists/$SUITE/InRelease" || die "could not fetch InRelease for $SUITE"
gpgv --keyring "$KEYRING" "$T/InRelease" 2>"$T/gpgv.err" || { cat "$T/gpgv.err" >&2; die "InRelease for $SUITE does not verify"; }

vu="$(sed -n 's/^Valid-Until: //p' "$T/InRelease" | head -1)"
[ -n "$vu" ] || die "InRelease for $SUITE has no Valid-Until"
left=$(( ( $(date -u -d "$vu" +%s) - $(date -u +%s) ) / 86400 ))
echo "$SUITE: verified; valid until $vu ($left day(s) left)"
[ "$left" -ge "$MIN" ] || die "$SUITE expires in $left day(s) (< $MIN): re-sign it"
