# ck-ci

CourseKata's shared CI: the reusable workflows, actions and Renovate preset that other repositories' CI calls. What belongs here is in the name: only things another repository's CI calls. The OpenTofu modules that infrastructure code imports live in [ck-tf-modules](https://github.com/coursekata/ck-tf-modules), and workflows tied to the delivery control plane, such as the plan workflow, stay in ck-tooling.

The repository is public, so a workflow in either organization calls it with no token. It pins nothing in another repository, so a release here never waits on one elsewhere.

## Contents

| Path | Called by |
|---|---|
| `image/build-action`, `image/check-health-action`, `image/push-action` and `image/release-action` | A repository's image workflow. Each image is built once and tested on that build, the caller's checks run before anything is pushed, the push sends exactly the tested bytes, and only the head of the branch releases: a release copies that digest when it differs from the latest release and does nothing for an unchanged image. A consumer pins a release by digest, and Renovate moves the pin. [`image/README.md`](image/README.md) is the contract. |
| `quality/scan-secrets-action` and `quality/scan-cves-action` | A step in any repository's CI job, for the secret scan and the CVE scan. |
| `quality/run-hooks-action` | A step in any repository's CI job, to run that repository's own pre-commit hooks. |
| `tf-quality/check-action`, with the hook config it runs and its own hooks' scripts in `tf-quality/` | A step in an OpenTofu repository's CI job, for the OpenTofu checks. |
| `.github/workflows/quality.yml` | Any repository's `ci.yml`, to run both scans as a job of their own. |
| `.github/workflows/tf-quality.yml` | Each OpenTofu repository's `ci.yml`, to run both scans and the OpenTofu checks as a job of their own. |
| `.github/workflows/renovate.yml` | The Renovate workflow of a repository whose CI holds cloud credentials. |
| `renovate/default.json` | Every repository's `renovate.json`, through `extends`. |
| `renovate/ecr-image-pin.json` | A consumer's `renovate.json`, through `extends`, for each tfvars pin of an image the image pipeline released. |

## Pinning and releases

A caller pins a workflow or action by a release tag, never a commit SHA. GitHub resolves a SHA from any fork of a public repository, so a reviewer cannot tell a fork's commit from one here, while a `v*` tag resolves only here and a ruleset blocks moving or deleting it. The caller's dependency bot moves the pin and keeps the tag form.

```yaml
jobs:
  quality:
    uses: coursekata/ck-ci/.github/workflows/tf-quality.yml@vX.Y.Z
```

```yaml
    steps:
      - uses: coursekata/ck-ci/image/build-action@vX.Y.Z
```

Releases follow SemVer. While the version is 0.y.z, MINOR marks a change a caller must make and PATCH covers everything else. A release is a new tag, never a moved one, and a lightweight one: `git tag vX.Y.Z <commit> && git push origin vX.Y.Z`. Actions resolves a same-repository reference inside a called workflow at the object the caller's tag names, and an annotated tag's object is the tag, not its commit, so a workflow that calls another here would fail a caller on an annotated tag at startup with no jobs. GitHub has confirmed the bug and given no date for a fix.

## Quality checks (`quality/` and `tf-quality/`)

Each check is an action, and a workflow is a job that runs a standard set of them. A workflow holds no check of its own, so a repository gets the same check whether it calls the workflow or runs the action as a step. Every action needs no secret from the caller, runs on a GitHub-hosted Linux runner, runs its tools at the versions pinned here, and never reads the caller's `.pre-commit-config.yaml`, apart from `run-hooks-action`, which runs it. A tool version moves here, in a release, so a caller's checks change only when it moves to that release.

| Action | What it fails on | What the caller's job gives it |
|---|---|---|
| `quality/scan-secrets-action` | A secret anywhere in the history, since a secret committed and later deleted is still disclosed to anyone who can clone. | A checkout with `fetch-depth: 0`. It fails on a shallow one rather than scan a single commit. |
| `quality/scan-cves-action` | A non-development dependency in any lockfile with a known, fixed HIGH or CRITICAL CVE. | A checkout. |
| `tf-quality/check-action` | The hooks in [`tf-quality/pre-commit-config.yaml`](tf-quality/pre-commit-config.yaml), run with prek over every tracked file. | A checkout with a `.tflint.hcl` at its root, and `tofu-version` when the default is not the version the repository requires. |
| `quality/run-hooks-action` | The repository's own hooks, run with prek over every tracked file. | A checkout, and whatever those hooks need installed. |

`check-action` bans plan-time code-execution constructs, JSON configuration, which the ban cannot read, and a committed `testing = true` before anything initialises, then runs `tofu fmt`, `tofu validate` in every directory with a `.tf` or `.tofu` file, `tflint`, one `trivy config` from the root and `tofu test`. Each hook runs even when one before it failed, though a failed ban stops them all, since the first init runs provider code. A caller's `.tflint.hcl` and `.trivyignore` set how strict a tool is, not whether it runs.

**The workflows are the standard sets.** `quality.yml` runs both scans in one job. `tf-quality.yml` runs both scans and then `check-action` in one job, so an OpenTofu repository makes one call and cannot take half of it. A repository calls a workflow when it wants no decisions and can spare the job:

```yaml
jobs:
  quality:
    uses: coursekata/ck-ci/.github/workflows/tf-quality.yml@vX.Y.Z
    with:
      tofu_version: "<version>"
```

Set `tofu_version` to the exact OpenTofu version the calling repository requires, or omit the input to use the default in the selected ck-ci release.

**A repository that would rather not pay for another job runs the actions as steps in one it already has.** GitHub bills each job a whole minute at least, and the scans take seconds. The scans and `check-action` go first, before `run-hooks-action` and any other step that installs or runs the repository's code, so they read the repository as it was committed and nothing that code left behind. Each later check runs after a failure too, so one run reports all of them:

```yaml
  check:
    runs-on: ubuntu-latest
    permissions:
      contents: read
    steps:
      - uses: actions/checkout@<sha>
        with:
          fetch-depth: 0
          persist-credentials: false
      - uses: coursekata/ck-ci/quality/scan-secrets-action@vX.Y.Z
      - if: ${{ !cancelled() }}
        uses: coursekata/ck-ci/quality/scan-cves-action@vX.Y.Z
      # ...the repository's own setup, hooks and tests
```

A job that runs the checks this way should grant `contents: read` and hold no cloud credentials. The scanners are other projects' binaries, and one of them downloads a database. `check-action` runs the providers and tflint plugins the repository names, and it gives tflint the job's run token to fetch them with.

**A repository's own hooks are its own.** One that wants them in CI runs `run-hooks-action` after installing what they need. It always skips `gitleaks-system`, since a hook sees the working tree and `scan-secrets-action` scans the history. `skip-tf-quality: 'true'` skips every hook `check-action` runs, for a repository that copies them into its own config, and `skip` names any others:

```yaml
      - uses: coursekata/ck-ci/quality/run-hooks-action@vX.Y.Z
        with:
          skip-tf-quality: "true"
```

**The OpenTofu hooks run before a push too.** A repository copies `check-action`'s hook config into its own `.pre-commit-config.yaml`, with ck-ci at the release it pins, and Renovate's `pre-commit` manager moves both revs. The hooks take the file names prek passes, so on a commit they check only what it touches, apart from trivy, which scans the whole repository once whenever an OpenTofu file changes. `tofu test` runs on push instead, over every commit being pushed, since it takes tens of seconds in a large repository; `prek install` installs both hooks when the copy keeps the config's `default_install_hook_types`, and a clone whose hooks were installed before needs `prek install` again. It runs every suite whose module tree, as `tofu get` resolves it, holds a changed file: a change inside a module runs the suite of every module that calls it, and no other. Given every file, as `check-action` gives it, it runs every suite. A copy that drifts costs a red CI run, not a weaker check.

**A workflow runs its own repository's actions at its own commit.** A path inside a called workflow resolves in the caller's checkout, so each workflow first fetches this repository at the commit the caller pinned and runs the actions from there. A caller on a release therefore runs that release's actions, whether it calls the workflow or the actions.

This repository calls both workflows locally from `ci.yml`, `tf-quality.yml` against the fixture in `tf-quality/tests/fixture`, and runs its own hooks through `run-hooks-action`, so a change to a workflow or an action runs on its own pull request before any caller can pin it.

## Dependency updates (`renovate.yml` and `renovate/default.json`)

A repository whose CI holds cloud credentials calls the workflow at a pinned tag and extends the preset:

```yaml
# .github/workflows/renovate.yml
on:
  schedule: [{ cron: "0 13 * * 1" }]
  workflow_dispatch:
permissions:
  contents: write
  pull-requests: write
  issues: write
  statuses: write
  id-token: write
jobs:
  renovate:
    uses: coursekata/ck-ci/.github/workflows/renovate.yml@vX.Y.Z
```

Every caller grants `id-token: write`, since a called job may ask for no more than its caller grants and the workflow's job asks for it to assume a consumer's release-read role. In a repository that pins no image the identity reaches nothing: no role in the org trusts a default-branch subject except an image repository's own candidate role, which any job on that branch already carries.

```json
{ "extends": ["github>coursekata/ck-ci//renovate/default.json"] }
```

**The workflow is pinned and the preset is not.** A workflow executes code, so it is pinned by tag and the caller's dependency bot moves the pin. The preset is policy that executes nothing, so it resolves from `main` and a change reaches every repository at once, which is the point of having one.

**`renovate.yml` runs on each caller's own `GITHUB_TOKEN`**, not a central App. Pull requests opened that way arrive with their CI held for a person to release; an App would start those runs at once, and no App setting restores the hold. `statuses: write` is required: `minimumReleaseAge` is enforced as a branch status, and without it Renovate creates the branch, fails, and reports "Repository has changed during renovation" without opening the pull request.

**A consumer that pins an image** the image pipeline released, as `<release repository>:run-<run id>@sha256:<digest>` in a tfvars file or in `docker-bake.hcl`, extends `renovate/ecr-image-pin.json` as well and passes the workflow the repository's release-read role as `aws_role_arn`. Renovate then reads the release repository, orders its releases by run id, and moves the pin by pull request, one per consumer for all its pins, with no release age and no dashboard approval. In a bake file the pin is a variable default that a target's `contexts` names. Like `default.json`, the preset resolves from `main`.

A repository-scoped token cannot write under `.github/workflows`, so the preset leaves the `github-actions` manager off and Dependabot keeps that ecosystem. It cannot read Dependabot alerts either, so vulnerability alerts surface through Dependabot and the CVE gate rather than through Renovate.

## Working here

Run `prek install` once. The hooks need `gitleaks`, `jq`, `yq`, `tofu`, `shellcheck`, the `python3` that `.python-version` pins, and `bats` with its `bats-support` and `bats-assert` libraries. shellcheck is needed on `PATH` because actionlint checks the workflows' scripts only with it there; prek installs actionlint, the shellcheck hook, ruff, Pyrefly and Renovate's config validator itself. On macOS:

```sh
brew install prek gitleaks jq yq opentofu shellcheck bats-core
brew tap bats-core/bats-core
brew trust --formula bats-core/bats-core/bats-support
brew trust --formula bats-core/bats-core/bats-assert
brew install bats-support bats-assert
```

The image, quality and tf-quality tests run with the hooks. `release-action`'s tests are Python and the rest are bats suites; the tf-quality ones run real `tofu` on small modules that use only its built-in provider. The image integration suite in `image/tests/integration/` is bats too, but stays out of the hooks: it needs Docker, crane on PATH, a registry on `localhost:5000` and a docker-container builder as the current builder, which `.github/workflows/ci.yml` sets up.
