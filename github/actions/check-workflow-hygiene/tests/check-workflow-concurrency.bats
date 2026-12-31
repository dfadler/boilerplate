#!/usr/bin/env bats
# Tests for check-workflow-concurrency.sh. Each test writes its own workflow
# files under BATS_TEST_TMPDIR; nothing outside it is read.

setup() {
  SCRIPT="$BATS_TEST_DIRNAME/../check-workflow-concurrency.sh"
  WF="$BATS_TEST_TMPDIR/.github/workflows"
  mkdir -p "$WF"
}

@test "--help prints usage and exits 0" {
  run bash "$SCRIPT" --help
  [ "$status" -eq 0 ]
  [[ "$output" == *"Usage: check-workflow-concurrency.sh"* ]]
}

@test "a path that does not exist is a usage error" {
  run bash "$SCRIPT" "$BATS_TEST_TMPDIR/nope"
  [ "$status" -eq 2 ]
  [[ "$output" == *"no such file or directory"* ]]
}

@test "a top-level concurrency key passes" {
  printf 'name: a\nconcurrency:\n  group: x\njobs: {}\n' >"$WF/a.yml"
  run bash "$SCRIPT" "$WF"
  [ "$status" -eq 0 ]
}

@test "an opt-out comment with a reason passes" {
  printf '# concurrency: none — workflow_call only\nname: a\njobs: {}\n' >"$WF/a.yml"
  run bash "$SCRIPT" "$WF"
  [ "$status" -eq 0 ]
}

@test "an opt-out comment without a reason fails" {
  printf '# concurrency: none\nname: a\njobs: {}\n' >"$WF/a.yml"
  run bash "$SCRIPT" "$WF"
  [ "$status" -eq 1 ]
  [[ "$output" == *"$WF/a.yml"* ]]
}

@test "a nested concurrency key does not count as top-level" {
  printf 'name: a\njobs:\n  x:\n    concurrency: y\n' >"$WF/a.yaml"
  run bash "$SCRIPT" "$WF"
  [ "$status" -eq 1 ]
  [[ "$output" == *"$WF/a.yaml"* ]]
}

@test "only the file missing a policy is reported" {
  printf 'concurrency: x\n' >"$WF/good.yml"
  printf 'name: bad\n' >"$WF/bad.yml"
  run bash "$SCRIPT" "$WF"
  [ "$status" -eq 1 ]
  [[ "$output" == *"bad.yml"* ]]
  [[ "$output" != *"good.yml"* ]]
}

@test "with no arguments it checks .github/workflows in the current directory" {
  printf 'name: bad\n' >"$WF/bad.yml"
  cd "$BATS_TEST_TMPDIR"
  run bash "$SCRIPT"
  [ "$status" -eq 1 ]
  [[ "$output" == *".github/workflows/bad.yml"* ]]
}
