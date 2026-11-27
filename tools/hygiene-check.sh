#!/usr/bin/env bash
# Fail if the files under a directory contain something that must never be public.
#
#   hygiene-check.sh [DIR]          (default: the repository root)
#
# Built-in checks are generic on purpose: this repository is public, so it must
# not carry a list of internal names. Add your own patterns, one extended regex
# per line, in a file OUTSIDE the repository and point HYGIENE_DENYLIST at it.
# Run it over the repository AND over the tree before publishing.
set -euo pipefail

DIR="${1:-$(cd "$(dirname "$0")/.." && pwd)}"
cd "$DIR"
fail=0
report() { echo "HYGIENE: $*"; fail=1; }

# File names that mean "internal tooling leaked in".
while IFS= read -r f; do
  report "forbidden file: $f"
done < <(find . -path ./.git -prune -o \( -name AGENT.md -o -name CLAUDE.md -o -name .claude -o -name .obsidian -o -name '*.pem' -o -name '*.p12' -o -name '*.key' -o -name '.env' \) -print)

PATTERNS=(
  '-----BEGIN [A-Z ]*PRIVATE KEY'
  '\b(ghp_|github_pat_)[A-Za-z0-9_]{20,}'
  '\bAKIA[0-9A-Z]{16}\b'
  '\bxox[bap]-[0-9A-Za-z-]+'
  '\b192\.168\.[0-9]{1,3}\.[0-9]{1,3}\b'
  '\b10\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\b'
  '\b172\.(1[6-9]|2[0-9]|3[01])\.[0-9]{1,3}\.[0-9]{1,3}\b'
  '/Users/[A-Za-z]'
  '/home/[a-z][a-z0-9_-]+/'
  '\[\[[^]]+\]\]'
  '\.(internal|lan|corp)\b'
)
if [ -n "${HYGIENE_DENYLIST:-}" ]; then
  [ -f "$HYGIENE_DENYLIST" ] || { echo "HYGIENE_DENYLIST not found: $HYGIENE_DENYLIST" >&2; exit 2; }
  while IFS= read -r p; do [ -n "$p" ] && PATTERNS+=("$p"); done < "$HYGIENE_DENYLIST"
fi

for p in "${PATTERNS[@]}"; do
  # -I skips binary files; the script excludes itself because it contains the patterns.
  if hits="$(grep -rInE --exclude-dir=.git --exclude=hygiene-check.sh -e "$p" . 2>/dev/null)" && [ -n "$hits" ]; then
    while IFS= read -r h; do report "pattern /$p/ in $h"; done <<<"$hits"
  fi
done

[ "$fail" = 0 ] && echo "hygiene: clean ($DIR)"
exit "$fail"
