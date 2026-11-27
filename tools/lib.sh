# Shared helpers. Source this file; do not run it.

die()  { echo "error: $*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || die "missing command: $1"; }

# The only suites. Each has its own signing key (docs/KEY-CEREMONY.md).
SUITES="stable beta"

check_suite() {
  case " $SUITES " in
    *" $1 "*) ;;
    *) die "suite must be one of: $SUITES (got '$1')" ;;
  esac
}

# Default index lifetime, in days, per suite. The index is refused by apt after this.
default_valid_days() {
  case "$1" in
    stable) echo 60 ;;
    beta)   echo 30 ;;
  esac
}

# The text a person must type to promote packages into the public tree.
CONFIRM_TEXT="publish-binaries-of-private-source"
