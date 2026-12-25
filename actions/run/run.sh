#!/usr/bin/env bash
# Runs the customer's test command, then writes one summary of the runs it
# made. The runs directory must start empty, so only this command's runs are
# judged; the command never sees the agent key. Its exit status is kept for
# the verdict step, and a run that cannot be verified counts as an
# operational failure, never a pass.
set -euo pipefail
# shellcheck source=/dev/null
source "${ACTION_PATH:?}/../lib/common.sh"

[[ -n "${INPUT_COMMAND:-}" ]] || fail "command is required"
expected_runs="${INPUT_EXPECTED_RUNS:-}"
[[ -z "$expected_runs" || "$expected_runs" =~ ^[1-9][0-9]{0,3}$ ]] ||
  fail "expected-runs must be a whole number from 1"
workspace="$(cd "${GITHUB_WORKSPACE:-.}" && pwd -P)"
directory="$(cd "$workspace" && cd "${INPUT_WORKING_DIRECTORY:-.}" && pwd -P)" ||
  fail "working-directory does not exist"
[[ "$directory" == "$workspace" || "$directory" == "$workspace"/* ]] ||
  fail "working-directory must be inside the workspace"
runs="${INPUT_RUNS_DIRECTORY:-${RUNNER_TEMP:?}/mandateops-runs}"
[[ "$runs" == /* ]] || runs="$workspace/$runs"
mkdir -p "$runs"
runs="$(cd "$runs" && pwd -P)"
[[ "$runs" != "$directory" && "$runs" != "$directory"/* ]] ||
  fail "runs-directory must be outside working-directory"
[[ -z "$(ls -A "$runs")" ]] || fail "runs-directory must be empty, so only this job's runs are judged"
# Recorded first, so the evidence is kept even if a later step fails.
output runs-directory "$runs"

docker info >/dev/null 2>&1 || fail "Docker is not running on this runner; mandateops needs Docker Engine"
docker compose version >/dev/null 2>&1 || fail "Docker Compose v2 is needed"

marker="$runs/.started"
touch "$marker"
# Runs count when their directory changed after the marker; waiting one
# second keeps that true on file systems with one-second timestamps.
sleep 1
[[ -z "${MANDATEOPS_API_KEY:-}" ]] || echo "::add-mask::$MANDATEOPS_API_KEY"
exit_code=0
(cd "$directory" && MANDATEOPS_RUNS_DIR="$runs" \
  bash -euo pipefail -c "$INPUT_COMMAND") || exit_code=$?
output command-exit-code "$exit_code"

summary="$runs/mandateops-summary.json"
mandateops summarize --runs-dir "$runs" --since-marker "$marker" --out "$summary" ||
  fail "the runs could not be summarised"
made="$(jq '.runs | length' "$summary")"
if [[ -n "$expected_runs" && "$made" != "$expected_runs" ]]; then
  echo "::error title=mandateops::expected $expected_runs runs, the command made $made"
  output expected-runs-met false
else
  output expected-runs-met true
fi
output summary-path "$summary"
output verdict "$(jq -r '.worst // "none"' "$summary")"
output classes "$(jq -c '[.runs[].class] | unique' "$summary")"
output run-ids "$(jq -c '[.runs[].run_id]' "$summary")"
output record-paths "$(jq -c '[.runs[].record | select(. != null)]' "$summary")"
