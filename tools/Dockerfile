# Tool image: everything the scripts need, on the same Ubuntu release the packages target.
# The base is pinned by digest. Update it on purpose, then re-run `make test`.
FROM ubuntu:26.04@sha256:d66b366dac61b575bee2aef07e9c26e8070096fbe84a3d4d3eb0da069b5d76db

RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      apt-utils ca-certificates curl dpkg-dev git gnupg gpgv python3 xz-utils \
 && rm -rf /var/lib/apt/lists/*
