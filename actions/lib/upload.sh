#!/usr/bin/env bash
# Uploads every run in a summary with the mandateops CLI, in a job of its own
# that never ran the customer's test command: code that ran earlier in a job
# can reach every later step of it, so the key never shares a job with it.
# The key arrives as MANDATEOPS_API_KEY from the agent-key input; it is
# masked and read only by the CLI. An upload's outcome is reported apart
# from the verdict; with upload: required, anything but uploaded fails this
# step, never the verdict step.
#
#   INPUT_UPLOAD    auto | never | required
#   INPUT_API_URL   API base; empty lets the CLI use MANDATEOPS_API_URL or
#                   its default
#   SUMMARY         mandateops-summary.json
#   RUNS_DIRECTORY  where the runs are
#   MANDATEOPS_BIN  the binary setup installed, called by its path so a
#                   command earlier in the job cannot put another first on
#                   the PATH
set -euo pipefail
# shellcheck source=/dev/null
source "${ACTION_PATH:?}/../lib/common.sh"

mode="${INPUT_UPLOAD:-auto}"
case "$mode" in auto | never | required) ;; *) fail "upload must be auto, never or required" ;; esac
[[ -z "${MANDATEOPS_API_KEY:-}" ]] || echo "::add-mask::$MANDATEOPS_API_KEY"

finish() {
  output upload-status "$1"
  output dashboard-url "${dashboard_url:-}"
  echo "upload: $1"
  if [[ "$mode" == required && "$1" != uploaded ]]; then
    fail "upload is required but ended as $1"
  fi
  exit 0
}

# Runs started from a fork never upload, even if a key were present; an
# event that cannot be read counts as one.
[[ "$mode" != never ]] || finish skipped-disabled
event="${GITHUB_EVENT_PATH:-}"
if [[ -n "$event" ]]; then
  head_repository="$(jq -r '(.pull_request.head.repo.full_name // .workflow_run.head_repository.full_name) // empty' \
    "$event" 2>/dev/null)" || finish skipped-fork
  [[ -z "$head_repository" || "$head_repository" == "${GITHUB_REPOSITORY:-}" ]] || finish skipped-fork
fi
[[ -n "${MANDATEOPS_API_KEY:-}" ]] || finish skipped-no-key
[[ -f "${SUMMARY:?}" ]] || finish skipped-no-runs

# The worst outcome across runs is the status; the names are the CLI's.
rank() {
  case "$1" in
    uploaded) echo 0 ;; skipped-unverified) echo 1 ;; limit-reached) echo 2 ;;
    rejected) echo 3 ;; unauthorized) echo 4 ;; *) echo 5 ;;
  esac
}
# Only an api-url the workflow sets is passed; otherwise the CLI's built-in
# default. An inherited MANDATEOPS_API_URL is ignored.
unset MANDATEOPS_API_URL
api=()
[[ -z "${INPUT_API_URL:-}" ]] || api=(--api-url "$INPUT_API_URL")
# Bounded work: at most this many runs, and a deadline for all of them.
runs="$(jq '.runs | length' "$SUMMARY")"
((runs <= MANDATEOPS_UPLOAD_MAX_RUNS)) ||
  fail "the bundle holds $runs runs, more than the $MANDATEOPS_UPLOAD_MAX_RUNS uploaded at once"
deadline=$((SECONDS + MANDATEOPS_UPLOAD_DEADLINE_SECONDS))
status=uploaded
dashboard_url=""
while IFS= read -r run_id; do
  if ((SECONDS >= deadline)); then
    echo "::warning title=mandateops upload::stopped at the deadline; later runs were not uploaded"
    this=unreachable
    (($(rank "$this") > $(rank "$status"))) && status="$this"
    break
  fi
  if [[ ! "$run_id" =~ ^[A-Za-z0-9._:-]+$ || "$run_id" == . || "$run_id" == .. ||
    ! -d "$RUNS_DIRECTORY/$run_id" ]]; then
    echo "::warning title=mandateops upload::$(printf 'skipped a run id that is not a run: %s' "$run_id" | command_text)"
    this=rejected
  else
    report="$("${MANDATEOPS_BIN:?}" upload --run-dir "$RUNS_DIRECTORY/$run_id" ${api[@]+"${api[@]}"} \
      --attempts "$MANDATEOPS_UPLOAD_ATTEMPTS" --timeout-seconds "$MANDATEOPS_UPLOAD_TIMEOUT_SECONDS" || true)"
    this="$(jq -r '.status // "error"' <<<"$report" 2>/dev/null || echo error)"
    url="$(jq -r '.url // empty' <<<"$report" 2>/dev/null || true)"
    [[ -z "$url" ]] || dashboard_url="$url"
  fi
  if [[ "$this" != uploaded ]]; then
    echo "::warning title=mandateops upload::$(printf 'run %s: %s (the verdict is unchanged)' "$run_id" "$this" | command_text)"
  fi
  if (($(rank "$this") > $(rank "$status"))); then
    status="$this"
  fi
done < <(jq -r '.runs[].run_id' "$SUMMARY")
finish "$status"
