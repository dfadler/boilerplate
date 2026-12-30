# GitHub Actions

Rules for `.github/workflows/` and `github/actions/`. The comments in
[`reusable-ci.yml`](../.github/workflows/reusable-ci.yml) hold the consumer-facing
usage of each opt-in job; this file holds the rules behind the workflows.

## Pinning

- Pin every `uses:` that names another repository to a full commit SHA with a
  trailing version comment:
  `actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1`. GitHub
  calls this the only way to use an action as an immutable release
  ([secure use](https://docs.github.com/en/actions/reference/security/secure-use)).
- This includes this repo's own composite actions when a reusable workflow uses
  them: `dfadler/boilerplate/github/actions/<name>@<sha> # dfadler/boilerplate#<pr>`.
  A `./` path there would resolve against the **caller's** checkout and break every
  external consumer (dfadler/boilerplate#20); `@main` would change behavior for
  existing callers without review.
- So changing a composite action takes two steps: merge the change, then bump the
  SHA where it is used. Until the bump, CI runs the old version.
- Reusable workflows in this repo call each other by `./.github/workflows/…`, which
  takes no `@ref` and runs from the same commit as the caller
  ([reuse workflows](https://docs.github.com/en/actions/how-tos/reuse-automations/reuse-workflows)).
  A consumer who pins `reusable-ci.yml` therefore gets the matching `ci-*.yml` files.
- Downloads are pinned too: an exact version plus a recorded SHA256, verified
  **before** extracting or running (actionlint, betterleaks, shellcheck, Safe
  Chain). Never pipe `curl` into `tar` or a shell. A checksum we recorded ourselves
  only catches later tampering; it does not prove provenance.
- Container images are pinned by digest (`ci-semgrep.yml`).
- Dependabot ([config](../.github/dependabot.yml)) with `directory: /` searches
  `.github/workflows` and a root `action.yml`
  ([options reference](https://docs.github.com/en/code-security/reference/supply-chain-security/dependabot-options-reference)),
  so bump pins inside `github/actions/*/action.yml` by hand. It also leaves
  `with: ref:` alone: keep `issue-bot.yml`'s in step with its `uses:` SHA.

## Composite action or reusable workflow

- **Composite action** (`github/actions/<name>/`): shared _steps_ inside a job, such
  as installing a pinned tool or setting up pnpm. It runs in the caller's working
  directory, so locate its own scripts with `${{ github.action_path }}`. Leave
  checkout to the calling job.
- **Reusable workflow** (`workflow_call`): whole _jobs_ with their own runner and
  `permissions:`. `reusable-ci.yml` is a thin orchestrator over one `ci-*.yml` per
  check, so each check is named separately in the PR.
- Both live where they do for a reason: GitHub requires reusable workflows directly
  in `.github/workflows/`; everything else meant for consumers is under `github/`.
- `env:` set in the caller does not reach a called workflow
  ([reference](https://docs.github.com/en/actions/reference/workflows-and-actions/reusing-workflow-configurations)).
  Declare tool pins in the called file, and pass values as `inputs`.
- Pass secrets explicitly by name, not with `secrets: inherit`.

### Adding a check

1. Create `.github/workflows/ci-<name>.yml` with `on: workflow_call:`.
2. Call it from a job in `reusable-ci.yml` and add that job to `all-checks`'
   `needs:`.
3. Make it opt-in (default `false`) if it needs anything a consumer may not have.

Consumers require only `ci / all-checks`. Its `if: always()` matters: a skipped job
reports "Success" and does not block a merge even when required
([conditions](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/control-jobs-with-conditions)),
and without it a failed dependency would skip the sentinel. It fails on `failure` or
`cancelled` and lets `skipped` (disabled opt-ins) pass.

## Permissions

- Every workflow declares `permissions: contents: read` at the top, and the
  orchestrator repeats it on each calling job. Widen per job only.
- A `permissions:` block sets every scope it does not list to `none`
  ([syntax](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#permissions)),
  so a job adding a write scope must restate `contents: read` if it checks out.
- A called workflow can only keep or reduce the caller's permissions, never add to
  them
  ([reference](https://docs.github.com/en/actions/reference/workflows-and-actions/reusing-workflow-configurations)).
- A job needing extra scopes does not belong in `reusable-ci.yml` (see CodeQL under
  [Known failure patterns](#known-failure-patterns)).
- Every `actions/checkout` sets `persist-credentials: false`, so later steps,
  including PR-controlled scripts, can't read the token from git config. `true`
  needs a `# zizmor: ignore[artipacked]` annotation and a reason.

## Concurrency

- Every workflow has a top-level `concurrency:` block or the comment
  `# concurrency: none — <reason>`.
- PR/push entry points cancel superseded runs:

  ```yaml
  concurrency:
    group: ${{ github.workflow }}-${{ github.event.pull_request.number || github.ref }}
    cancel-in-progress: true
  ```

- `workflow_call`-only `ci-*.yml` files opt out; the caller's group covers them.
- `reusable-ci.yml` prefixes its group with `reusable-ci-`. In a called workflow
  `github.workflow` is the caller's name, so an unprefixed group equals the caller's
  and GitHub cancels the run as a deadlock.
- Opt out where cancelling midway is worse than finishing (`issue-bot.yml`).

`pnpm lint:actions` checks this, the `persist-credentials` rule and the timeout rule
below. CI runs the pinned `check-workflow-hygiene` action plus `actionlint` through
the `actionlint` job.

## Timeouts

- Every job sets `timeout-minutes`, or carries the comment
  `# timeout: none — <reason>` inside the job.
- A job that calls a reusable workflow with `uses:` can't set it
  ([supported keywords](https://docs.github.com/en/actions/reference/workflows-and-actions/reusing-workflow-configurations#supported-keywords-for-jobs-that-call-a-reusable-workflow));
  set it on the called workflow's jobs.

## Debugging a failing run

Escalate in this order:

1. Run the same command locally (`pnpm build`, `lint`, `typecheck`, `test`,
   `format:check`, `lint:actions`). Run `actionlint` for workflow syntax errors,
   including a run that failed with no jobs.
2. `gh pr checks`, then `gh run view <run-id> --log-failed`.
3. `gh api repos/<owner>/<repo>/actions/runs/<run-id>/jobs` for per-step status and
   timing.
4. `gh run rerun <run-id> --failed --debug` for step and runner debug logs on that
   re-run only
   ([re-running](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/re-run-workflows-and-jobs)).
   Prefer it to setting `ACTIONS_STEP_DEBUG` for every run.
5. Push a temporary diagnostic step on a branch, and remove it before merge.

The secret scan hides matches and scanner errors because logs are public. Reproduce
it locally with the same config; don't add output to the job.

## Known failure patterns

| Symptom                                                 | Cause                                                                                                                                                                                                           | Fix                                                                                            |
| ------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------- |
| Every caller fails at startup                           | A nested job asked for a scope the caller did not grant, even though its `if:` was false (observed with CodeQL's `security-events: write`, dfadler/boilerplate#46)                                              | Call that workflow as its own job with its own `permissions:`; require it in branch protection |
| Run cancelled as a deadlock                             | Called workflow's concurrency group equals the caller's (#46)                                                                                                                                                   | Prefix the group                                                                               |
| `build` fails only for external consumers               | A reusable workflow used a `./` composite action (#20)                                                                                                                                                          | Reference it as `owner/repo/path@<sha>`                                                        |
| A composite action or script fix has no effect in CI    | The `uses:` SHA still points at the old commit                                                                                                                                                                  | Bump the pin                                                                                   |
| Secret scan fails on a missing `PII_BETTERLEAKS_CONFIG` | The caller did not set or pass the secret (Dependabot runs only warn)                                                                                                                                           | Pass `pii-betterleaks-config`                                                                  |
| A hung step holds a runner for hours                    | Jobs default to `timeout-minutes: 360` ([syntax](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#jobsjob_idtimeout-minutes))                                                 | Set `timeout-minutes` (`pnpm lint:actions` checks it)                                          |
| A required check stays "Pending"                        | The whole workflow was skipped by a path or branch filter ([syntax](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#onpushpull_requestpull_request_targetpathspaths-ignore)) | Keep filters off workflows that provide required checks; skip at job level                     |

Add a row only for a failure that happened or that GitHub documents.
