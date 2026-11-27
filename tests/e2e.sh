#!/usr/bin/env bash
# End-to-end test, run inside the tool image (Ubuntu 26.04). It uses THROWAWAY keys that
# exist only in a temporary directory. It builds a tree, signs it, serves it over local
# HTTP and points the real apt at it, then breaks the tree in several ways and checks
# that apt refuses each one.
set -uo pipefail
SRC="$(cd "$(dirname "$0")/.." && pwd)"
T="$SRC/tools"
W="$(mktemp -d)"
export GNUPGHOME="$W/gnupg"; mkdir -m 700 "$GNUPGHOME"
PASS=0; FAIL=0
ok()  { echo "PASS  $*"; PASS=$((PASS+1)); }
bad() { echo "FAIL  $*"; FAIL=$((FAIL+1)); [ -f "$W/out" ] && sed 's/^/        | /' "$W/out" | tail -8; }
must()      { local d="$1"; shift; if "$@" >"$W/out" 2>&1; then ok "$d"; else bad "$d (exit $?)"; fi; }
must_fail() { local d="$1"; shift; if "$@" >"$W/out" 2>&1; then bad "$d (succeeded, should have failed)"; else ok "$d"; fi; }
trap 'kill "${SRV:-0}" 2>/dev/null; rm -rf "$W"' EXIT

echo "== apt: $(apt-get --version | head -1); gpg: $(gpg --version | head -1)"

# --- throwaway keys: one per suite, Ed25519 v4, as the key procedure requires
mkkey() { gpg --batch --pinentry-mode loopback --passphrase '' --quick-generate-key "BenixOS TEST $1 (throwaway)" ed25519 sign 2y >/dev/null 2>&1
          gpg --with-colons --list-keys "BenixOS TEST $1 (throwaway)" | awk -F: '/^fpr/{print $10; exit}'; }
FPR_S="$(mkkey stable)"; FPR_B="$(mkkey beta)"
[ -n "$FPR_S" ] && [ -n "$FPR_B" ] && [ "$FPR_S" != "$FPR_B" ] && ok "two distinct throwaway keys" || { bad "key generation"; exit 1; }
gpg --export "$FPR_S" > "$W/stable.pgp"; gpg --export "$FPR_B" > "$W/beta.pgp"

# --- test packages
mkdeb() { # name version arch
  local d="$W/pkg/$1_$2_$3"; mkdir -p "$d/DEBIAN" "$d/usr/share/doc/$1"
  printf 'Package: %s\nVersion: %s\nArchitecture: %s\nMaintainer: Test <noreply@example.invalid>\nSection: misc\nPriority: optional\nDescription: test package\n' "$1" "$2" "$3" > "$d/DEBIAN/control"
  echo "$1 $2" > "$d/usr/share/doc/$1/hello"
  dpkg-deb --root-owner-group -Zxz --build "$d" "$W/$1_$2_$3.deb" >/dev/null
}
mkdeb benixos-test-hello 1.0 all; mkdeb benixos-test-hello 1.1 all; mkdeb benixos-test-tool 2.0 amd64
mkdeb other-test-pkg 1.0 all; mkdeb benixos-test-arm 1.0 arm64

TREE="$W/tree"; mkdir -p "$TREE"

# --- promote: the guards
must_fail "promote refuses without the confirmation text"   "$T/promote.sh" --suite stable --root "$TREE" "$W/benixos-test-hello_1.0_all.deb"
must_fail "promote refuses a wrong confirmation text"       "$T/promote.sh" --suite stable --root "$TREE" --confirm yes "$W/benixos-test-hello_1.0_all.deb"
must_fail "promote refuses a package not named benixos-*"   "$T/promote.sh" --suite stable --root "$TREE" --confirm publish-binaries-of-private-source "$W/other-test-pkg_1.0_all.deb"
must_fail "promote refuses arm64"                           "$T/promote.sh" --suite stable --root "$TREE" --confirm publish-binaries-of-private-source "$W/benixos-test-arm_1.0_arm64.deb"
must_fail "promote refuses an unknown suite"                "$T/promote.sh" --suite nightly --root "$TREE" --confirm publish-binaries-of-private-source "$W/benixos-test-hello_1.0_all.deb"
C=publish-binaries-of-private-source
must "promote stable packages" "$T/promote.sh" --suite stable --root "$TREE" --confirm "$C" "$W/benixos-test-hello_1.0_all.deb" "$W/benixos-test-tool_2.0_amd64.deb"
must "promote is idempotent for identical content" "$T/promote.sh" --suite stable --root "$TREE" --confirm "$C" "$W/benixos-test-hello_1.0_all.deb"
cp "$W/benixos-test-hello_1.0_all.deb" "$W/orig.deb"
echo "changed" > "$W/pkg/benixos-test-hello_1.0_all/usr/share/doc/benixos-test-hello/hello"
dpkg-deb --root-owner-group -Zxz --build "$W/pkg/benixos-test-hello_1.0_all" "$W/changed.deb" >/dev/null
cp "$W/changed.deb" "$W/benixos-test-hello_1.0_all.deb"
must_fail "promote refuses same version with different content" "$T/promote.sh" --suite stable --root "$TREE" --confirm "$C" "$W/benixos-test-hello_1.0_all.deb"
cp "$W/orig.deb" "$W/benixos-test-hello_1.0_all.deb"
must "promote a beta package" "$T/promote.sh" --suite beta --root "$TREE" --confirm "$C" "$W/benixos-test-hello_1.1_all.deb"

# --- build, sign, verify
must "build stable index" "$T/build-tree.sh" --suite stable --root "$TREE"
must "build beta index"   "$T/build-tree.sh" --suite beta   --root "$TREE"
must "sign stable"        "$T/sign-release.sh" --suite stable --root "$TREE" --key "$FPR_S" --homedir "$GNUPGHOME" --batch
must "sign beta"          "$T/sign-release.sh" --suite beta   --root "$TREE" --key "$FPR_B" --homedir "$GNUPGHOME" --batch
must_fail "sign refuses a key name instead of a fingerprint" "$T/sign-release.sh" --suite stable --root "$TREE" --key "BenixOS" --homedir "$GNUPGHOME" --batch
must "verify stable (with signatures)" python3 "$T/verify_tree.py" --root "$TREE" --suite stable --keyring "$W/stable.pgp"
must "verify beta (with signatures)"   python3 "$T/verify_tree.py" --root "$TREE" --suite beta   --keyring "$W/beta.pgp"
must_fail "verify rejects stable against the beta key" python3 "$T/verify_tree.py" --root "$TREE" --suite stable --keyring "$W/beta.pgp"

# --- serve copies of the tree and point real apt at them
mkdir -p "$W/serve"
python3 -m http.server 8089 --bind 127.0.0.1 --directory "$W/serve" >/dev/null 2>&1 & SRV=$!
sleep 1
variant() { rm -rf "$W/serve/$1"; cp -a "$TREE" "$W/serve/$1"; }
apt_update() { # name suite keyfile
  local n="$1" s="$2" k="$3" sd="$W/apt/$1"; rm -rf "$sd"; mkdir -p "$sd/sources.d" "$sd/lists/partial" "$sd/cache/archives/partial"
  cat > "$sd/sources.d/t.sources" <<EOF
Types: deb
URIs: http://127.0.0.1:8089/$n
Suites: $s
Components: main
Architectures: amd64
Signed-By: $k
EOF
  APT=(apt-get -o Dir::Etc::sourcelist=/dev/null -o Dir::Etc::sourceparts="$sd/sources.d" -o Dir::State::lists="$sd/lists"
       -o Dir::Cache="$sd/cache" -o Dir::Etc::trusted=/dev/null -o Dir::Etc::trustedparts=/dev/null -o Debug::NoLocking=1)
  "${APT[@]}" update
}

variant good
must "apt update accepts the signed stable suite" apt_update good stable "$W/stable.pgp"
sd="$W/apt/good"
"${APT[@]}" install -d -y benixos-test-hello >"$W/out" 2>&1 && ls "$sd/cache/archives/"benixos-test-hello_1.0_all.deb >/dev/null 2>&1 && ok "apt downloads a promoted package" || bad "apt download"
must "apt update accepts the signed beta suite with the beta key" apt_update good beta "$W/beta.pgp"
must_fail "apt refuses stable when only the beta key is trusted" apt_update good stable "$W/beta.pgp"
must_fail "apt refuses beta when only the stable key is trusted" apt_update good beta "$W/stable.pgp"

variant tampered-packages
for f in "$W"/serve/tampered-packages/dists/stable/main/binary-amd64/Packages*; do printf 'x' >> "$f"; done
must_fail "apt refuses a tampered Packages file" apt_update tampered-packages stable "$W/stable.pgp"

variant tampered-release
sed -i 's/^Description: .*/Description: edited after signing/' "$W/serve/tampered-release/dists/stable/InRelease"
must_fail "apt refuses an edited InRelease" apt_update tampered-release stable "$W/stable.pgp"

variant unsigned
rm -f "$W/serve/unsigned/dists/stable/InRelease" "$W/serve/unsigned/dists/stable/Release.gpg"
must_fail "apt refuses an unsigned suite" apt_update unsigned stable "$W/stable.pgp"

variant wrongkey
rm -rf "$W/serve/wrongkey/dists/stable/InRelease" "$W/serve/wrongkey/dists/stable/Release.gpg"
"$T/sign-release.sh" --suite stable --root "$W/serve/wrongkey" --key "$FPR_B" --homedir "$GNUPGHOME" --batch >/dev/null 2>&1
must_fail "apt refuses stable signed with the beta key" apt_update wrongkey stable "$W/stable.pgp"

variant expired
"$T/build-tree.sh" --suite stable --root "$W/serve/expired" --valid-until "Mon, 01 Jan 2024 00:00:00 UTC" >/dev/null
"$T/sign-release.sh" --suite stable --root "$W/serve/expired" --key "$FPR_S" --homedir "$GNUPGHOME" --batch >/dev/null 2>&1
grep -q '^Valid-Until: ' "$TREE/dists/stable/Release" && ok "built Release carries Valid-Until" || bad "built Release has no Valid-Until"
must_fail "apt refuses an expired suite (Valid-Until in the past)" apt_update expired stable "$W/stable.pgp"
grep -qi 'expired' "$W/out" && ok "... and says it is expired (refused for the right reason)" || bad "expired refusal did not mention expiry"
must_fail "verify rejects an expired suite" python3 "$T/verify_tree.py" --root "$W/serve/expired" --suite stable --keyring "$W/stable.pgp"

# --- the verifier itself catches damage
cp -a "$TREE" "$W/damaged"; printf 'x' >> "$W/damaged/dists/stable/main/binary-amd64/Packages"
must_fail "verify catches a modified Packages file" python3 "$T/verify_tree.py" --root "$W/damaged" --suite stable --keyring "$W/stable.pgp"
cp -a "$TREE" "$W/damaged2"; : > "$W/damaged2/pool/stable/b/benixos-test-tool/benixos-test-tool_2.0_amd64.deb"
must_fail "verify catches a modified package file" python3 "$T/verify_tree.py" --root "$W/damaged2" --suite stable --keyring "$W/stable.pgp"
cp -a "$TREE" "$W/damaged3"; touch "$W/damaged3/dists/stable/extra-file"
must_fail "verify catches an unexpected file under dists/" python3 "$T/verify_tree.py" --root "$W/damaged3" --suite stable --keyring "$W/stable.pgp"

# --- live check (against the local server)
must      "check-live passes with plenty of validity left" "$T/check-live.sh" --base http://127.0.0.1:8089/good --suite stable --keyring "$W/stable.pgp" --min-days 14
must_fail "check-live fails when expiry is near (min-days 90 vs 60-day index)" "$T/check-live.sh" --base http://127.0.0.1:8089/good --suite stable --keyring "$W/stable.pgp" --min-days 90
must_fail "check-live fails with the wrong key" "$T/check-live.sh" --base http://127.0.0.1:8089/good --suite stable --keyring "$W/beta.pgp"

# --- keyring package
must "build the keyring package" "$T/build-keyring-deb.sh" --stable-key "$W/stable.pgp" --beta-key "$W/beta.pgp" --version 1 --out "$W/kr"
KD="$W/kr/benixos-archive-keyring_1_all.deb"
dpkg-deb -c "$KD" | grep -q 'usr/share/keyrings/benixos-stable.pgp' && dpkg-deb -c "$KD" | grep -q 'etc/apt/sources.list.d/benixos-beta.sources' && ok "keyring package lists both keys and both sources" || bad "keyring package contents"
dpkg-deb --fsys-tarfile "$KD" | tar -xO ./etc/apt/sources.list.d/benixos-beta.sources 2>/dev/null | grep -q '^Enabled: no' && ok "beta source ships disabled" || bad "beta source not disabled"
dpkg-deb --fsys-tarfile "$KD" | tar -xO ./etc/apt/sources.list.d/benixos-stable.sources 2>/dev/null | grep -q '^Signed-By: /usr/share/keyrings/benixos-stable.pgp$' && ok "stable source trusts only the stable key" || bad "stable Signed-By"
gpg --batch --pinentry-mode loopback --passphrase '' --export-secret-keys "$FPR_S" > "$W/secret.pgp" 2>/dev/null
must_fail "keyring builder refuses a file containing a secret key" "$T/build-keyring-deb.sh" --stable-key "$W/secret.pgp" --beta-key "$W/beta.pgp" --version 2 --out "$W/kr2"
must "the keyring package is itself promotable" "$T/promote.sh" --suite stable --root "$TREE" --confirm "$C" "$KD"

# --- hygiene
mkdir -p "$W/dirty"; printf 'host %s.%s.1.5\n' 192 168 > "$W/dirty/a.txt"   # built at run time so this file does not match itself
must_fail "hygiene flags a private address" "$T/hygiene-check.sh" "$W/dirty"
rm -rf "$W/dirty"; mkdir -p "$W/dirty"; touch "$W/dirty/AGENT.md"
must_fail "hygiene flags AGENT.md" "$T/hygiene-check.sh" "$W/dirty"
must "hygiene is clean on this repository" "$T/hygiene-check.sh" "$SRC"

echo; echo "== $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
