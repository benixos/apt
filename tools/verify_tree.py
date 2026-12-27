#!/usr/bin/env python3
"""Check one suite of a built apt tree. Exit 0 only if every check passes.

    verify_tree.py --root TREE --suite stable [--keyring FILE] [--max-valid-days N]

Checks: the files that must exist (and nothing else under dists/<suite>); every
hash and size listed in Release; Packages against the .deb files in pool/<suite>;
Suite and Codename; Valid-Until present, in the future and not too far out; and,
with --keyring, both signatures plus InRelease carrying the same text as Release.
"""
import argparse
import datetime
import email.utils
import hashlib
import os
import re
import subprocess
import sys

SUITES = ("stable", "beta")
ALLOWED = {
    "Release", "Release.gpg", "InRelease",
    "main/binary-amd64/Packages", "main/binary-amd64/Packages.gz", "main/binary-amd64/Packages.xz",
}

problems = []


def bad(msg):
    problems.append(msg)
    print("FAIL", msg)


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def parse_stanza(text):
    """RFC 822 style: returns {field: value} with continuation lines joined by newlines."""
    fields, cur = {}, None
    for line in text.splitlines():
        if not line.strip():
            continue
        if line[0] in " \t" and cur:
            fields[cur] += "\n" + line.strip()
        else:
            name, _, value = line.partition(":")
            cur = name.strip()
            fields[cur] = value.strip()
    return fields


def parse_packages(text):
    return [parse_stanza(block) for block in re.split(r"\n\s*\n", text.strip()) if block.strip()]


def clearsigned_body(text):
    lines = text.split("\n")
    try:
        start = lines.index("-----BEGIN PGP SIGNED MESSAGE-----") + 1
    except ValueError:
        return None
    i = start
    while i < len(lines) and lines[i] != "":
        name, sep, _ = lines[i].partition(": ")
        if not sep or not name.isascii() or not name.isalpha():
            return None
        i += 1
    if i >= len(lines):
        return None
    body_start = i + 1
    try:
        sig = lines.index("-----BEGIN PGP SIGNATURE-----", body_start)
    except ValueError:
        return None
    return "\n".join(line[2:] if line.startswith("- ") else line for line in lines[body_start:sig])


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", required=True)
    ap.add_argument("--suite", required=True, choices=SUITES)
    ap.add_argument("--keyring")
    ap.add_argument("--max-valid-days", type=int, default=90)
    a = ap.parse_args()

    dist = os.path.join(a.root, "dists", a.suite)
    pool = os.path.join(a.root, "pool", a.suite)

    # 1. exactly the expected files
    present = set()
    for dp, _, fns in os.walk(dist):
        for fn in fns:
            present.add(os.path.relpath(os.path.join(dp, fn), dist))
    for missing in sorted(ALLOWED - present):
        bad(f"missing dists/{a.suite}/{missing}")
    for extra in sorted(present - ALLOWED):
        bad(f"unexpected file dists/{a.suite}/{extra}")
    if problems:
        return finish()

    # 2. Release fields
    release_text = open(os.path.join(dist, "Release"), encoding="utf-8").read()
    rel = parse_stanza(release_text)
    if rel.get("Suite") != a.suite:
        bad(f"Suite is {rel.get('Suite')!r}, expected {a.suite!r}")
    if rel.get("Codename") != a.suite:
        bad(f"Codename is {rel.get('Codename')!r}, expected {a.suite!r}")
    if rel.get("Architectures") != "amd64":
        bad(f"Architectures is {rel.get('Architectures')!r}, expected 'amd64'")
    if rel.get("Components") != "main":
        bad(f"Components is {rel.get('Components')!r}, expected 'main'")

    # 3. Valid-Until
    vu = rel.get("Valid-Until")
    if not vu:
        bad("Release has no Valid-Until")
    else:
        when = email.utils.parsedate_to_datetime(vu)
        now = datetime.datetime.now(datetime.timezone.utc)
        if when <= now:
            bad(f"Valid-Until {vu} is in the past")
        elif (when - now).days > a.max_valid_days:
            bad(f"Valid-Until {vu} is more than {a.max_valid_days} days away")

    # 4. every hash and size listed in Release
    listed = 0
    for line in rel.get("SHA256", "").splitlines():
        if not line.strip():
            continue
        digest, size, path = line.split()
        full = os.path.join(dist, path)
        listed += 1
        if not os.path.isfile(full):
            bad(f"Release lists {path}, which does not exist")
            continue
        if os.path.getsize(full) != int(size):
            bad(f"{path}: size differs from Release")
        if sha256(full) != digest:
            bad(f"{path}: SHA256 differs from Release")
    if listed == 0:
        bad("Release lists no SHA256 entries")

    # 5. Packages against the pool
    packages = parse_packages(open(os.path.join(dist, "main/binary-amd64/Packages"), encoding="utf-8").read())
    by_file = {}
    for p in packages:
        fn = p.get("Filename", "")
        by_file[fn] = p
        if not fn.startswith(f"pool/{a.suite}/"):
            bad(f"{p.get('Package')}: Filename {fn!r} is outside pool/{a.suite}/")
        if not p.get("Package", "").startswith("benixos-"):
            bad(f"package {p.get('Package')!r} does not start with 'benixos-'")
        if p.get("Architecture") not in ("amd64", "all"):
            bad(f"{p.get('Package')}: architecture {p.get('Architecture')!r} is not amd64 or all")
        full = os.path.join(a.root, fn)
        if not os.path.isfile(full):
            bad(f"{p.get('Package')}: {fn} does not exist")
        else:
            if sha256(full) != p.get("SHA256"):
                bad(f"{fn}: SHA256 differs from Packages")
            if os.path.getsize(full) != int(p.get("Size", "-1")):
                bad(f"{fn}: size differs from Packages")
    on_disk = set()
    for dp, _, fns in os.walk(pool):
        for fn in fns:
            on_disk.add(os.path.relpath(os.path.join(dp, fn), a.root))
    for f in sorted(on_disk - set(by_file)):
        bad(f"{f} is in the pool but not in Packages")

    # 6. signatures
    if a.keyring:
        for args, what in (
            (["gpgv", "--keyring", a.keyring, os.path.join(dist, "Release.gpg"), os.path.join(dist, "Release")], "Release.gpg"),
            (["gpgv", "--keyring", a.keyring, os.path.join(dist, "InRelease")], "InRelease"),
        ):
            r = subprocess.run(args, capture_output=True, text=True)
            if r.returncode != 0:
                bad(f"{what} does not verify against the keyring: {r.stderr.strip().splitlines()[-1] if r.stderr.strip() else ''}")
        body = clearsigned_body(open(os.path.join(dist, "InRelease"), encoding="utf-8").read())
        if body is None:
            bad("InRelease is not a clearsigned message")
        elif body.rstrip("\n") != release_text.rstrip("\n"):
            bad("InRelease text differs from Release")
    else:
        print("note: no --keyring given; signatures were not checked")

    return finish(len(packages), listed)


def finish(npk=0, listed=0):
    if problems:
        print(f"\n{len(problems)} problem(s)")
        return 1
    print(f"ok: {npk} package(s), {listed} hashed index file(s)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
