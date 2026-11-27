#!/usr/bin/env bash
# Assemble the site and publish it to the gh-pages branch as ONE orphan commit.
#
#   publish-pages.sh --tree TREE [--site DIR] [--keys DIR] [--remote URL] [--push] [--no-cname]
#
# Without --push this is a dry run: it builds the commit in a temporary clone and
# lists what would be published. With --push it force-pushes gh-pages, so the
# repository never accumulates history of old trees.
#
# The tree holds only packages that were promoted on purpose. Run hygiene-check.sh
# on it first; this script runs it again and refuses to continue if it fails.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
HERE="$(cd "$(dirname "$0")/.." && pwd)"

TREE=""; SITE="$HERE/site"; KEYS="$HERE/keys"; REMOTE=""; PUSH=0; CNAME=1
while [ $# -gt 0 ]; do
  case "$1" in
    --tree)     TREE="${2:?}"; shift 2 ;;
    --site)     SITE="${2:?}"; shift 2 ;;
    --keys)     KEYS="${2:?}"; shift 2 ;;
    --remote)   REMOTE="${2:?}"; shift 2 ;;
    --push)     PUSH=1; shift ;;
    --no-cname) CNAME=0; shift ;;
    *) die "unknown option: $1" ;;
  esac
done
[ -d "$TREE" ] || die "--tree must be a directory"
need git
[ -n "$REMOTE" ] || REMOTE="$(git -C "$HERE" remote get-url origin)"

W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
mkdir -p "$W/pages"
cp -R "$SITE"/. "$W/pages"/
[ -d "$TREE/dists" ] && cp -R "$TREE/dists" "$W/pages/dists"
[ -d "$TREE/pool" ]  && cp -R "$TREE/pool"  "$W/pages/pool"
if ls "$KEYS"/*.pgp >/dev/null 2>&1; then mkdir -p "$W/pages/keys"; cp "$KEYS"/*.pgp "$W/pages/keys/"; fi
touch "$W/pages/.nojekyll"
[ "$CNAME" = 1 ] || rm -f "$W/pages/CNAME"

"$HERE/tools/hygiene-check.sh" "$W/pages"

cd "$W/pages"
git init -q -b gh-pages
git config user.name  "${PAGES_COMMIT_NAME:-$(git -C "$HERE" config user.name)}"
git config user.email "${PAGES_COMMIT_EMAIL:-$(git -C "$HERE" config user.email)}"
git add -A
git commit -q -s -m "Publish $(date -u +%Y-%m-%dT%H:%MZ)" -m "Assisted-by: LLM"
echo "would publish $(git ls-files | wc -l | tr -d ' ') file(s):"; git ls-files | head -40
if [ "$PUSH" = 1 ]; then
  git push --force "$REMOTE" gh-pages:gh-pages
  echo "pushed gh-pages to $REMOTE"
else
  echo "dry run: nothing pushed (use --push)"
fi
