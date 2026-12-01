#!/usr/bin/env bash
# Prints the hook ids run-hooks-action skips, separated by commas: gitleaks-system, every hook the
# OpenTofu bar names when TF_QUALITY is true, and the ids in EXTRA.
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
ids=gitleaks-system
if [ "${TF_QUALITY:-false}" = true ]; then
  ids+=,$(yq '[.repos[].hooks[].id] | unique | map(select(. != "gitleaks-system")) | join(",")' "$root/tf-quality/pre-commit-config.yaml")
fi
if [ -n "${EXTRA:-}" ]; then
  ids+=,$EXTRA
fi
echo "$ids"
