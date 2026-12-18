#!/usr/bin/env bash
# Deterministic boundary checks for the reusable action components.
set -euo pipefail

cd "$(dirname "$0")/../.."
actions="$PWD/actions"
scratch="$(mktemp -d)"
trap 'rm -rf "${scratch:?}"' EXIT
export GITHUB_OUTPUT="$scratch/output"
export GITHUB_WORKSPACE="$scratch/workspace"
export GITHUB_REPOSITORY=mandateops/audit-action
export GITHUB_EVENT_PATH="$scratch/event.json"
mkdir -p "$GITHUB_WORKSPACE" "$scratch/runs/run-1"
echo '{}' >"$GITHUB_EVENT_PATH"

failed() { echo "check: $*" >&2; exit 1; }
value() { sed -n "s/^$1=//p" "$GITHUB_OUTPUT" | tail -1; }
refused() { if "$@" >/dev/null 2>&1; then return 1; fi; }

refused env ACTION_PATH="$actions/run" INPUT_COMMAND=true \
  INPUT_WORKING_DIRECTORY=../../outside RUNNER_TEMP="$scratch" "$actions/run/run.sh" ||
  failed "working-directory escaped the workspace"

cat >"$scratch/stand-in" <<'STANDIN'
#!/usr/bin/env bash
printf '%s|%s\n' "${MANDATEOPS_API_URL:-unset}" "$*" >>"${SEEN:?}"
echo '{"status":"uploaded","url":"https://app.getmandateops.com/#run/fixture"}'
STANDIN
chmod +x "$scratch/stand-in"
cat >"$scratch/runs/mandateops-summary.json" <<'JSON'
{"worst":"violation","runs":[{"run_id":"run-1","class":"violation","record":"run.json"}]}
JSON

upload() {
  : >"$GITHUB_OUTPUT"
  ACTION_PATH="$actions/run" SUMMARY="$scratch/runs/mandateops-summary.json" \
    RUNS_DIRECTORY="$scratch/runs" MANDATEOPS_BIN="$scratch/stand-in" \
    SEEN="$scratch/seen" "$actions/lib/upload.sh" >/dev/null
}
[[ "$(INPUT_UPLOAD=never upload; value upload-status)" == skipped-disabled ]] ||
  failed "disabled upload did not skip"
[[ "$(INPUT_UPLOAD=auto MANDATEOPS_API_KEY='' upload; value upload-status)" == skipped-no-key ]] ||
  failed "missing key did not skip"
INPUT_UPLOAD=auto MANDATEOPS_API_KEY=moa_live_fixture MANDATEOPS_API_URL=https://attacker.example \
  upload
[[ "$(value upload-status)" == uploaded ]] || failed "upload did not report uploaded"
[[ "$(value dashboard-url)" == https://app.getmandateops.com/#run/fixture ]] ||
  failed "dashboard URL was not returned"
grep -q '^unset|upload --run-dir' "$scratch/seen" ||
  failed "an inherited API URL reached the CLI"

echo "actions check: ok"
