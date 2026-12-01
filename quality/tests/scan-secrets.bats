load helper

# A stand-in gitleaks first on PATH, recording that it ran.
fake_gitleaks() {
  mkdir -p bin
  printf '#!/bin/sh\nprintf "%%s\\n" "$*" >"%s/gitleaks-args"\n' "$PWD" >bin/gitleaks
  chmod +x bin/gitleaks
  PATH="$PWD/bin:$PATH"
}

# A repository with two commits, at ./full.
two_commits() {
  git init -q full
  for message in one two; do
    git -C full -c user.name=t -c user.email=t@example.com -c commit.gpgsign=false \
      commit -q --allow-empty -m "$message"
  done
}

@test "a full checkout is scanned" {
  fake_gitleaks
  two_commits
  cd full
  run bash "$ACTIONS/scan-secrets-action/scan-secrets.sh"
  assert_success
  [ -f ../gitleaks-args ]
}

@test "a shallow checkout fails before anything is scanned" {
  fake_gitleaks
  two_commits
  git clone -q --depth 1 "file://$PWD/full" shallow
  cd shallow
  run bash "$ACTIONS/scan-secrets-action/scan-secrets.sh"
  assert_failure
  assert_output --partial "fetch-depth: 0"
  [ ! -f ../gitleaks-args ]
}
