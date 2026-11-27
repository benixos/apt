#!/usr/bin/env bash
# Sign dists/<suite>/Release, producing InRelease (clearsigned) and Release.gpg (detached).
#
#   sign-release.sh --suite stable --root TREE --key FINGERPRINT [--homedir DIR] [--batch]
#
# For the real keys this runs on the machine holding the hardware token, and gpg
# asks for the token PIN. CI never runs it for stable or beta.
# --homedir and --batch exist for the test suite's throwaway keys.
set -euo pipefail
. "$(dirname "$0")/lib.sh"

SUITE=""; ROOT=""; KEY=""; HOMEDIR=""; BATCH=0
while [ $# -gt 0 ]; do
  case "$1" in
    --suite)   SUITE="${2:?}"; shift 2 ;;
    --root)    ROOT="${2:?}"; shift 2 ;;
    --key)     KEY="${2:?}"; shift 2 ;;
    --homedir) HOMEDIR="${2:?}"; shift 2 ;;
    --batch)   BATCH=1; shift ;;
    *) die "unknown option: $1" ;;
  esac
done
[ -n "$SUITE" ] && [ -n "$ROOT" ] && [ -n "$KEY" ] || die "usage: sign-release.sh --suite S --root TREE --key FINGERPRINT"
check_suite "$SUITE"; need gpg
case "$KEY" in *[!0-9A-Fa-f]*) die "--key must be a full hex fingerprint, not a name" ;; esac
[ "${#KEY}" -eq 40 ] || [ "${#KEY}" -eq 64 ] || die "--key must be a full fingerprint (40 or 64 hex digits)"

D="$ROOT/dists/$SUITE"
[ -f "$D/Release" ] || die "$D/Release not found; run build-tree.sh first"

GPG=(gpg)
[ -n "$HOMEDIR" ] && GPG+=(--homedir "$HOMEDIR")
[ "$BATCH" = 1 ] && GPG+=(--batch --pinentry-mode loopback --passphrase "")
GPG+=(--local-user "${KEY}!" --digest-algo SHA512)

rm -f "$D/InRelease" "$D/Release.gpg"
"${GPG[@]}" --armor --detach-sign --output "$D/Release.gpg" "$D/Release"
"${GPG[@]}" --clearsign           --output "$D/InRelease"   "$D/Release"
echo "signed dists/$SUITE with key ${KEY}"
