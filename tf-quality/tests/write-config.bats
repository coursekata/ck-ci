load helper

OURS='https://github.com/coursekata/ck-ci'

# tree: a copy of the script in a repository of its own, whose hooks and bar the test then writes.
tree() {
  mkdir -p repo/tf-quality/check-action
  cp "$HOOKS/check-action/write-config.sh" repo/tf-quality/check-action/
}

@test "every hook of ours the bar names runs from a script in this copy" {
  run bash "$HOOKS/check-action/write-config.sh" out.yaml
  assert_success
  named=$(OURS="$OURS" yq '[.repos[] | select(.repo == strenv(OURS)) | .hooks[].id] | sort | join(" ")' "$HOOKS/pre-commit-config.yaml")
  written=$(yq '[.repos[] | select(.repo == "local") | .hooks[].id] | sort | join(" ")' out.yaml)
  assert_equal "$written" "$named"
  while IFS= read -r entry; do
    [ -x "$entry" ]
    [ "$(dirname "$entry")" = "$HOOKS" ]
  done < <(yq '.repos[] | select(.repo == "local") | .hooks[].entry' out.yaml)
  run yq '[.repos[] | select(.repo == "'"$OURS"'")] | length' out.yaml
  assert_output 0
}

@test "a hook keeps its declaration, under what the bar sets for it" {
  tree
  cat >repo/.pre-commit-hooks.yaml <<'YAML'
- id: one
  name: declared name
  entry: tf-quality/one.sh
  language: script
  files: \.tf$
YAML
  cat >repo/tf-quality/pre-commit-config.yaml <<YAML
repos:
  - repo: $OURS
    rev: v0.0.0
    hooks:
      - id: one
        files: \.tofu$
        stages: [pre-push]
YAML
  run bash repo/tf-quality/check-action/write-config.sh out.yaml
  assert_success
  run yq -o json -I 0 '.repos[0].hooks[0] | [.name, .files, .stages[0]]' out.yaml
  assert_output '["declared name","\\.tofu$","pre-push"]'
}

@test "fails when the bar names a hook this repository does not declare" {
  tree
  cat >repo/.pre-commit-hooks.yaml <<'YAML'
- id: one
  name: one
  entry: tf-quality/one.sh
  language: script
YAML
  cat >repo/tf-quality/pre-commit-config.yaml <<YAML
repos:
  - repo: $OURS
    rev: v0.0.0
    hooks:
      - id: one
      - id: two
YAML
  run bash repo/tf-quality/check-action/write-config.sh out.yaml
  assert_failure
  assert_output --partial "names 2"
}
