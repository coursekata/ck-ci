#!/usr/bin/env bash
# Scans every commit the checkout fetched for secrets, and fails on a checkout that fetched too few.
set -euo pipefail

if [ "$(git rev-parse --is-shallow-repository)" != false ]; then
  echo "::error::The checkout is shallow, so the scan would read one commit. Check out with fetch-depth: 0."
  exit 1
fi

# --verbose so a failure names the file, commit, rule and fingerprint. Without it the job reports
# only a count, and the author cannot tell what to rotate or what to suppress without re-running the
# scan locally. --redact keeps the matched value out of the log.
#
# This reads every ref the checkout fetched, not just the pull request: a secret on any branch is
# disclosed to anyone who can clone, so it should fail the repository, not just its own pull request.
exec gitleaks git --redact --verbose --no-banner
