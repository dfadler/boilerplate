#!/usr/bin/env bats
# Tests for check-job-timeouts.sh. Each test writes its own workflow files
# under BATS_TEST_TMPDIR; nothing outside it is read.

setup() {
  SCRIPT="$BATS_TEST_DIRNAME/../check-job-timeouts.sh"
  WF="$BATS_TEST_TMPDIR/wf.yml"
}

@test "--help prints usage and exits 0" {
  run bash "$SCRIPT" -h
  [ "$status" -eq 0 ]
  [[ "$output" == *"Usage: check-job-timeouts.sh"* ]]
}

@test "a path that does not exist is a usage error" {
  run bash "$SCRIPT" "$BATS_TEST_TMPDIR/nope"
  [ "$status" -eq 2 ]
  [[ "$output" == *"no such file or directory"* ]]
}

@test "a job with timeout-minutes passes" {
  cat >"$WF" <<'YAML'
jobs:
  build:
    runs-on: ubuntu-latest
    timeout-minutes: 10
    steps:
      - run: true
YAML
  run bash "$SCRIPT" "$WF"
  [ "$status" -eq 0 ]
}

@test "a job without timeout-minutes is reported with its file, line and id" {
  cat >"$WF" <<'YAML'
name: x
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - run: true
YAML
  run bash "$SCRIPT" "$WF"
  [ "$status" -eq 1 ]
  [[ "$output" == *"$WF:3: job 'build'"* ]]
}

@test "a step's own timeout-minutes does not count for the job" {
  cat >"$WF" <<'YAML'
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - run: true
        timeout-minutes: 5
YAML
  run bash "$SCRIPT" "$WF"
  [ "$status" -eq 1 ]
  [[ "$output" == *"job 'build'"* ]]
}

@test "a job that calls a reusable workflow is skipped" {
  cat >"$WF" <<'YAML'
jobs:
  ci:
    uses: ./.github/workflows/reusable-ci.yml
YAML
  run bash "$SCRIPT" "$WF"
  [ "$status" -eq 0 ]
}

@test "an opt-out comment with a reason inside the job passes" {
  cat >"$WF" <<'YAML'
jobs:
  build:
    # timeout: none — waits on a manual approval
    runs-on: ubuntu-latest
YAML
  run bash "$SCRIPT" "$WF"
  [ "$status" -eq 0 ]
}

@test "only the job missing a timeout is reported" {
  cat >"$WF" <<'YAML'
jobs:
  good:
    timeout-minutes: 5
    runs-on: ubuntu-latest
  bad:
    runs-on: ubuntu-latest
YAML
  run bash "$SCRIPT" "$WF"
  [ "$status" -eq 1 ]
  [[ "$output" == *"job 'bad'"* ]]
  [[ "$output" != *"job 'good'"* ]]
}
