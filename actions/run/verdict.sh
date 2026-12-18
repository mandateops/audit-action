#!/usr/bin/env bash
# Fails the job when any run's result is one the caller fails on, when no
# run was summarised or not as many as expected, or when the test command
# failed.
set -euo pipefail
# shellcheck source=/dev/null
source "${ACTION_PATH:?}/../lib/common.sh"

fail_on="${INPUT_FAIL_ON-violation,unknown,operational_failure}"
fail_on="${fail_on// /}"
[[ -n "$fail_on" ]] || fail "fail-on cannot be empty; it would hide violations"
IFS=',' read -r -a chosen <<<"$fail_on"
for class in "${chosen[@]}"; do
  case "$class" in violation | unknown | operational_failure) ;; *) fail "fail-on has an unknown class '$class'" ;; esac
done
worst="${VERDICT:-none}"
[[ "$worst" != none ]] || fail "no run was summarised; see the earlier steps"
[[ "${EXPECTED_RUNS_MET:-true}" == true ]] || fail "the command did not make the expected number of runs"
classes="${CLASSES:-[]}"
for class in "${chosen[@]}"; do
  if jq -e --arg class "$class" 'index($class) != null' <<<"$classes" >/dev/null; then
    fail "a run's result is $class"
  fi
done
[[ "${COMMAND_EXIT_CODE:-0}" == 0 ]] || fail "the test command failed (exit ${COMMAND_EXIT_CODE})"
echo "mandateops: $worst"
