# Security policy

## Reporting a vulnerability

Please report privately. Use GitHub's private vulnerability reporting: open the repository's **Security** tab and choose **Report a vulnerability**. Do not open a public issue for a security problem.

Useful to include: what you found, how to reproduce it, and which suite or file it affects.

## What counts

This repository is the supply path for software that runs with root privileges on the machines that install it. We treat these as security issues:

- anything that lets an unsigned, wrongly signed, expired or altered index be accepted by `apt`
- anything that lets a package be replaced after publication, or promoted without the confirmation
- a weakness in how keys are generated, stored, published or rotated
- secrets or private material found anywhere in the repository or the published branch

## Supported versions

Nothing is published yet, so there is no supported release. This section will list the supported suites once there is one.

## What to expect

We will acknowledge a report, say whether we consider it valid, and tell you when it is fixed. Keys that may have been exposed are revoked and replaced; users are told how to move to the new key.
