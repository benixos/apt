#!/usr/bin/env bash
# Check that a file holds only PUBLIC OpenPGP key(s) that are fit to sign a suite.
#
#   check-key.sh [--min-days N] FILE...
#
# Each file may hold one key, or two (the active key and a standby; see
# docs/KEY-CEREMONY.md). Every key must be: a primary key with signing capability,
# EdDSA on ed25519, a v4 key (40-hex fingerprint), not expired or revoked, with an
# expiry set that is at least N days away (default 1). A secret key anywhere in
# the file is refused. Prints one line per key: the fingerprint and its expiry.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
need gpg

MIN_DAYS=1
FILES=()
while [ $# -gt 0 ]; do
  case "$1" in
    --min-days) MIN_DAYS="${2:?}"; shift 2 ;;
    --*) die "unknown option: $1" ;;
    *) FILES+=("$1"); shift ;;
  esac
done
[ "${#FILES[@]}" -gt 0 ] || die "usage: check-key.sh [--min-days N] FILE..."
now="$(date -u +%s)"

for f in "${FILES[@]}"; do
  [ -f "$f" ] || die "not a file: $f"
  out="$(gpg --show-keys --with-colons --fingerprint "$f" 2>/dev/null)" || die "$f is not an OpenPGP key file"
  if grep -q '^sec:' <<<"$out" || grep -q '^ssb:' <<<"$out"; then die "$f contains a SECRET key; refusing"; fi
  n="$(grep -c '^pub:' <<<"$out" || true)"
  { [ "$n" -ge 1 ] && [ "$n" -le 2 ]; } || die "$f must hold one key, or two (active and standby); found $n"
  while IFS='|' read -r validity algo caps expires curve fpr; do
    case "$validity" in e|r|i|d) die "$f: key $fpr is expired, revoked or invalid ($validity)" ;; esac
    [ "$algo" = 22 ]        || die "$f: key $fpr is not EdDSA (algorithm $algo)"
    [ "$curve" = ed25519 ]  || die "$f: key $fpr is not on curve ed25519 ($curve)"
    [ "${#fpr}" -eq 40 ]    || die "$f: key $fpr is not a v4 key (fingerprint length ${#fpr})"
    case "$caps" in *s*) ;; *) die "$f: key $fpr cannot sign (capabilities '$caps')" ;; esac
    [ -n "$expires" ]       || die "$f: key $fpr has no expiry; set one (docs/KEY-CEREMONY.md)"
    left=$(( (expires - now) / 86400 ))
    [ "$left" -ge "$MIN_DAYS" ] || die "$f: key $fpr expires in $left day(s), less than $MIN_DAYS"
    echo "$fpr  expires in $left day(s)  ($f)"
  done < <(awk -F: '/^pub:/{v=$2;a=$4;e=$7;c=$12;cv=$17;want=1} /^fpr:/&&want{print v"|"a"|"c"|"e"|"cv"|"$10; want=0}' <<<"$out")
done
