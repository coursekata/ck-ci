# Each test runs an action's script from a small repository it writes into its own temp directory.
bats_require_minimum_version 1.5.0
# bats sets its own BATS_LIB_PATH, so the usual install folders are added to it, not defaulted.
export BATS_LIB_PATH="$BATS_LIB_PATH:/usr/lib:/opt/homebrew/lib:/usr/local/lib"
bats_load_library bats-support
bats_load_library bats-assert

ACTIONS="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
export ACTIONS

# git exports its repository variables to a hook, and a test's own git commands would inherit them
# and work on the committing repository instead.
setup() {
  while IFS= read -r v; do
    unset "$v"
  done < <(git rev-parse --local-env-vars)
  cd "$BATS_TEST_TMPDIR" || return
}
