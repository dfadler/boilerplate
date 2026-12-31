#!/usr/bin/env bats
# Tests for check-persist-credentials.sh. Each test writes its own workflow
# files under BATS_TEST_TMPDIR; nothing outside it is read.

setup() {
  SCRIPT="$BATS_TEST_DIRNAME/../check-persist-credentials.sh"
  WF="$BATS_TEST_TMPDIR/wf.yml"
}

@test "--help prints usage and exits 0" {
  run bash "$SCRIPT" --help
  [ "$status" -eq 0 ]
  [[ "$output" == *"Usage: check-persist-credentials.sh"* ]]
}

@test "a path that does not exist is a usage error" {
  run bash "$SCRIPT" "$BATS_TEST_TMPDIR/nope"
  [ "$status" -eq 2 ]
  [[ "$output" == *"no such file or directory"* ]]
}

@test "persist-credentials: false passes" {
  cat >"$WF" <<'YAML'
jobs:
  build:
    steps:
      - uses: actions/checkout@abc # v7
        with:
          persist-credentials: false
      - run: true
YAML
  run bash "$SCRIPT" "$WF"
  [ "$status" -eq 0 ]
}

@test "a checkout step with no persist-credentials key is reported at its line" {
  cat >"$WF" <<'YAML'
jobs:
  build:
    steps:
      - uses: actions/checkout@abc # v7
      - run: true
YAML
  run bash "$SCRIPT" "$WF"
  [ "$status" -eq 1 ]
  [[ "$output" == *"$WF:4: actions/checkout step has no explicit 'persist-credentials' key"* ]]
}

@test "uses: on the line after the dash is still recognised" {
  cat >"$WF" <<'YAML'
jobs:
  build:
    steps:
      - name: Checkout
        uses: actions/checkout@abc # v7
YAML
  run bash "$SCRIPT" "$WF"
  [ "$status" -eq 1 ]
  [[ "$output" == *"$WF:5:"* ]]
}

@test "persist-credentials: true without an annotation is reported" {
  cat >"$WF" <<'YAML'
jobs:
  build:
    steps:
      - uses: actions/checkout@abc # v7
        with:
          persist-credentials: true
YAML
  run bash "$SCRIPT" "$WF"
  [ "$status" -eq 1 ]
  [[ "$output" == *"$WF:6: persist-credentials: true with no"* ]]
}

@test "persist-credentials: true with an adjacent annotation passes" {
  cat >"$WF" <<'YAML'
jobs:
  build:
    steps:
      - uses: actions/checkout@abc # v7
        with:
          # zizmor: ignore[artipacked] the next step pushes a tag
          persist-credentials: true
YAML
  run bash "$SCRIPT" "$WF"
  [ "$status" -eq 0 ]
}

@test "a step that is not a checkout is ignored" {
  cat >"$WF" <<'YAML'
jobs:
  build:
    steps:
      - uses: actions/cache@abc # v6
        with:
          path: |
            - not-a-step
      - run: echo done
YAML
  run bash "$SCRIPT" "$WF"
  [ "$status" -eq 0 ]
}

@test "the last step in a file is still judged" {
  cat >"$WF" <<'YAML'
jobs:
  build:
    steps:
      - run: true
      - uses: actions/checkout@abc # v7
        with:
          persist-credentials: false
      - uses: actions/checkout@abc # v7
YAML
  run bash "$SCRIPT" "$WF"
  [ "$status" -eq 1 ]
  [[ "$output" == *"$WF:8:"* ]]
}
