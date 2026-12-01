#!/usr/bin/env bash
# Installs the gitleaks release GITLEAKS_VERSION names, checked against that release's checksums,
# into a folder of its own that later steps find on PATH.
set -euo pipefail

case "$(uname -s)-$(uname -m)" in
  Linux-x86_64) arch=x64 ;;
  Linux-aarch64 | Linux-arm64) arch=arm64 ;;
  *)
    echo "::error::scan-secrets-action installs gitleaks on Linux x64 and arm64 only, not $(uname -s) $(uname -m)."
    exit 1
    ;;
esac

ver="${GITLEAKS_VERSION#v}"
tgz="gitleaks_${ver}_linux_${arch}.tar.gz"
base="https://github.com/gitleaks/gitleaks/releases/download/v${ver}"
dir=$(mktemp -d "${RUNNER_TEMP:-/tmp}/gitleaks.XXXXXX")
cd "$dir"
curl -fsSL --retry 3 -O "${base}/${tgz}"
curl -fsSL --retry 3 -O "${base}/gitleaks_${ver}_checksums.txt"
grep " ${tgz}$" "gitleaks_${ver}_checksums.txt" | sha256sum -c --quiet -
tar -xzf "${tgz}" gitleaks
echo "$dir" >>"$GITHUB_PATH"
