# BenixOS packages

Debian packages for BenixOS on Ubuntu 26.04 LTS (amd64), to be served at <https://apt.benixos.com>.

> **Status: not yet populated.** The first `stable` signing key exists (see [keys/README.md](keys/README.md)), but there is no standby key and no packages yet, so there is nothing to install. Do not add this repository to a machine until the fingerprints are published here and in a second independent place, and the standby key has shipped.

## What this repository holds

Tooling, documentation and tests. The package files and the signed index are not kept on `main`. They are published to the `gh-pages` branch, which GitHub Pages serves, as a single commit each time.

| Path | What |
|---|---|
| `tools/` | Promote packages, build the index, sign it, verify it, publish it, and check a live suite |
| `tests/` | An end-to-end test: the real Ubuntu 26.04 `apt` against a tree built and signed with throwaway keys, including the cases it must refuse |
| `site/` | The landing page and `CNAME` copied into the published branch |
| `keys/` | Public signing keys, added when the keys exist |
| `docs/` | How a release is published, and the key procedure |

## How trust works

| Rule | Why |
|---|---|
| Two suites, `stable` and `beta`. `beta` is installed disabled, and is not opened until it has its own signing token. | A user opts in to the less tested one. |
| Each suite has its own signing key. A suite's sources entry names only that suite's key file. | `apt` only warns when an index names the wrong suite, so the key is what stops one suite being accepted as the other. |
| A suite's key file also holds a cold standby key. | A lost token is replaced without every user having to re-trust by hand. |
| Signing keys live on hardware tokens. Automated builds never hold them. | Whoever holds the key effectively has root on every machine that installs from it. |
| Every index has a `Valid-Until`: 60 days for `stable`, 30 for `beta`. | A frozen or stale mirror is refused, not trusted. |
| A published version is immutable. The same file name with different content is refused. | Nothing is replaced behind a user's back. |
| Only packages named `benixos-*`, for `amd64` or `all`, can be promoted. | Keeps the repository to what it is for. |
| A package reaches the public tree only by an explicit, confirmed promotion. | Nothing is published by accident. |

The tests check these rules, not just the happy path: a tampered index, an edited `InRelease`, an unsigned suite, a wrong key, a key for the other suite and an expired index are each refused by `apt` itself. Key rules are tested too: an expired, RSA, non-signing or never-expiring key is refused, a standby key is accepted, and a suite signed by two keys is accepted by either.

## Scope

Some packages published here will be built from source that is not yet public, so a stranger cannot rebuild them yet. Each release says which. The tooling in this repository is open and builds for anyone.

## Install

Not available yet. This section will carry the exact steps once the standby key has shipped. The first `stable` key's fingerprint is in [keys/README.md](keys/README.md); do not trust it from this repository alone until it is also published in a second independent place.

## Build and test

Needs Docker.

```sh
make test       # end-to-end test in Ubuntu 26.04, throwaway keys
make hygiene    # fail on private addresses, key material, internal files
```

[docs/OPERATIONS.md](docs/OPERATIONS.md) describes a release. [docs/KEY-CEREMONY.md](docs/KEY-CEREMONY.md) describes the key procedure; it is a draft until it has been reviewed.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Report a vulnerability as described in [SECURITY.md](SECURITY.md).

## AI assistance

Parts of this repository were designed, written and tested with AI tools. A person reviews what is merged and is responsible for it. AI-assisted commits carry an `Assisted-by:` line.

## Licence

Apache-2.0. See [LICENSE](LICENSE).
