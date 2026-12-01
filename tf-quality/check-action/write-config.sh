#!/usr/bin/env bash
# write-config.sh <file>: writes the bar's hook config with this repository's own hooks run from the
# copy this script sits in, not fetched at the release the config names. A hook keeps what
# .pre-commit-hooks.yaml declares for it, under whatever the config sets.
set -euo pipefail

out=$1
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
ours='https://github.com/coursekata/ck-ci'

cp "$root/tf-quality/pre-commit-config.yaml" "$out"
named=$(OURS="$ours" yq '[.repos[] | select(.repo == strenv(OURS)) | .hooks[].id] | length' "$out")

# shellcheck disable=SC2016 # $defs and $hook are yq's variables
OURS="$ours" ROOT="$root" DEFS="$root/.pre-commit-hooks.yaml" yq -i '
  load(strenv(DEFS)) as $defs
  | (.repos[] | select(.repo == strenv(OURS))) |= (
      .repo = "local"
      | del(.rev)
      | .hooks |= map(
          . as $hook
          | ($defs[] | select(.id == $hook.id)) * $hook
          | .entry = strenv(ROOT) + "/" + .entry
          | .language = "system"
        )
    )
' "$out"

# A hook the config names and .pre-commit-hooks.yaml lacks would otherwise drop out unnoticed.
written=$(ROOT="$root" yq '[.repos[] | select(.repo == "local") | .hooks[] | select(.entry == strenv(ROOT) + "/*")] | length' "$out")
if [ "$named" -eq 0 ] || [ "$written" -ne "$named" ]; then
  echo "::error::The bar names $named of this repository's hooks and $written could be written."
  exit 1
fi
