#!/usr/bin/env bash
# Verify every job under .github/workflows/ sets `timeout-minutes`, or records
# why not. A job without one runs for up to GitHub's default of 360 minutes
# when a step hangs. actionlint has no rule for a missing key.
#
# A job that calls a reusable workflow (job-level `uses:`) is skipped: GitHub
# does not allow `timeout-minutes` there. The called workflow's own jobs carry
# the limit.
set -uo pipefail

EXIT_OK=0
EXIT_FAILURE=1
EXIT_USAGE=2

usage() {
  cat <<'USAGE'
Usage: check-job-timeouts.sh [-h|--help] [path ...]

Fails if a job in a workflow file under the given path(s) (default:
.github/workflows) has neither a job-level `timeout-minutes:` key nor an
explicit opt-out comment inside the job of the form:

  # timeout: none — <reason>

Jobs that call a reusable workflow (`uses:`) are skipped.

Accepts individual .yml/.yaml files and/or directories (searched
recursively) as arguments.
USAGE
}

for arg in "$@"; do
  case "$arg" in
    -h | --help)
      usage
      exit "$EXIT_OK"
      ;;
  esac
done

targets=("$@")
[ "${#targets[@]}" -eq 0 ] && targets=(.github/workflows)

for t in "${targets[@]}"; do
  if [ ! -e "$t" ]; then
    echo "check-job-timeouts.sh: no such file or directory: $t" >&2
    exit "$EXIT_USAGE"
  fi
done

# Prints "file:line: job 'id'" for each job with no timeout. Indentation-based:
# the first line under `jobs:` sets the job-id indent, and the first line under
# a job sets its key indent, so a step's own `timeout-minutes` does not count.
# ponytail: block-style YAML only; a flow-style job (`id: {...}`) is reported.
# shellcheck disable=SC2016 # awk program, not shell expansion
program='
function flush() {
  if (job != "" && !ok) print FILENAME ":" line ": job \047" job "\047"
  job = ""
}
/^["\047]?jobs["\047]?:[[:space:]]*(#.*)?$/ { in_jobs = 1; job_indent = 0; next }
in_jobs && /^[^[:space:]#]/ { flush(); in_jobs = 0 }
!in_jobs || /^[[:space:]]*$/ { next }
{ match($0, /^ */); indent = RLENGTH }
/^[[:space:]]*#/ {
  if (indent > job_indent && $0 ~ /^ *#[[:space:]]*timeout:[[:space:]]*none[[:space:]]*(—|-)[[:space:]]+[^[:space:]]/) ok = 1
  next
}
!job_indent { job_indent = indent }
indent == job_indent {
  flush()
  job = $1
  sub(/:.*/, "", job)
  line = FNR
  ok = 0
  key_indent = 0
  next
}
!key_indent { key_indent = indent }
indent == key_indent && /^ *["\047]?(timeout-minutes|uses)["\047]?:/ { ok = 1 }
END { flush() }
'

missing=()

while IFS= read -r -d '' file; do
  while IFS= read -r problem; do
    missing+=("$problem")
  done < <(awk "$program" "$file")
done < <(find "${targets[@]}" -type d -name node_modules -prune -o -type f \( -name '*.yml' -o -name '*.yaml' \) -print0)

if [ "${#missing[@]}" -gt 0 ]; then
  echo "::error::Job(s) with no 'timeout-minutes' and no opt-out comment:" >&2
  printf '  %s\n' "${missing[@]}" >&2
  echo "Add 'timeout-minutes:' to the job, or record a deliberate opt-out inside it as:" >&2
  echo '  # timeout: none — <reason>' >&2
  exit "$EXIT_FAILURE"
fi

echo "✓ Every job sets timeout-minutes or explains why not."
