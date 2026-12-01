load helper

BAR="$ACTIONS/../tf-quality/pre-commit-config.yaml"

@test "the secret hook is skipped whatever the inputs" {
  run bash "$ACTIONS/run-hooks-action/skip.sh"
  assert_output gitleaks-system
}

@test "skip-tf-quality skips every hook the bar runs, each once" {
  TF_QUALITY=true run bash "$ACTIONS/run-hooks-action/skip.sh"
  assert_success
  assert_equal "$(tr ',' '\n' <<<"$output" | sort)" "$(yq '.repos[].hooks[].id' "$BAR" | sort -u)"
}

@test "the caller's ids are skipped too" {
  EXTRA=eslint,typecheck TF_QUALITY=true run bash "$ACTIONS/run-hooks-action/skip.sh"
  assert_output --regexp '^gitleaks-system,.*,eslint,typecheck$'
}

@test "fails when the bar cannot be read" {
  mkdir -p copy/quality/run-hooks-action
  cp "$ACTIONS/run-hooks-action/skip.sh" copy/quality/run-hooks-action/
  TF_QUALITY=true run bash copy/quality/run-hooks-action/skip.sh
  assert_failure
}
