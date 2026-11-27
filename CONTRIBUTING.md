# Contributing

Thank you for helping. This repository is the supply path for software that runs with root privileges, so changes are reviewed closely and kept small.

## Before you start

- Open an issue first for anything that changes how packages are promoted, signed, verified or published.
- You can build and test everything with Docker alone: `make test`. No private access is needed.
- Add a test for every behaviour you change. A rule that is not tested is not a rule. The tests in `tests/e2e.sh` show the style: each rule has a case where it must refuse.
- Keep the scripts plain `bash` and Python 3 standard library. No new runtime dependencies without a reason in the pull request.

## Sign your commits (DCO)

This project uses the [Developer Certificate of Origin 1.1](https://developercertificate.org/).
By adding a `Signed-off-by` line you certify that you wrote the change or have the right to submit it
under the project's licence (Apache-2.0).

```sh
git commit -s -m "your message"      # adds: Signed-off-by: Your Name <you@example.com>
git rebase --signoff main            # add the line to commits you already made
```

Use your real name and a working email address. A check on every pull request fails if any
non-merge commit is missing the line.

Under section 5 of the Apache License 2.0, a contribution you submit is licensed under the same
terms as the project unless you state otherwise. There is no separate contributor agreement.

## What a pull request must pass

- `make test` and `make hygiene`.
- The DCO check.
- Nothing private: no internal hostnames or addresses, no key material, no agent or tooling files.

## Conduct

See [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md).
