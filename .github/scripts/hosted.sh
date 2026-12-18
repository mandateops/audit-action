#!/usr/bin/env bash
set -euo pipefail

: "${SCENARIOS:?}"
: "${GITHUB_OUTPUT:?}"
[[ -n "${MANDATEOPS_API_KEY:-}" ]] || { echo "api-key is required in hosted mode" >&2; exit 1; }
run_ids=()
verdict=unknown
dashboard_url=https://app.getmandateops.com
IFS=',' read -r -a scenarios <<<"$SCENARIOS"
[[ "${#scenarios[@]}" -gt 0 ]] || { echo "scenario(s) is required in hosted mode" >&2; exit 1; }
for scenario in "${scenarios[@]}"; do
  scenario="${scenario#"${scenario%%[![:space:]]*}"}"
  scenario="${scenario%"${scenario##*[![:space:]]}"}"
  [[ -n "$scenario" ]] || continue
  case "${RUNNER:-github-actions}" in managed|github-actions|customer-hosted) ;; *) echo "runner is invalid" >&2; exit 1 ;; esac
  output="$(mandateops hosted submit --scenario "$scenario" --runner "${RUNNER:-github-actions}")"
  job="$(sed -n 's/^.*status \([0-9a-f-]\{36\}\).*$/\1/p' <<<"$output" | tail -1)"
  [[ -n "$job" ]] || { echo "hosted submit did not return a job id" >&2; exit 1; }
  run_ids+=("$job")
  for attempt in $(seq 1 120); do
    status="$(mandateops hosted status "$job")"
    case "$status" in
      *"queued"*|*"running"*) sleep 5 ;;
      *"done"*)
        record="${RUNNER_TEMP:?}/mandateops-hosted-$job.json"
        mandateops hosted fetch "$job" --output "$record"
        raw_verdict="$(jq -r '.verdict // .outcome // .class // .name // "unknown"' "$record")"
        case "$raw_verdict" in
          *unknown*|*operational_failure*|*violation*|*fail*) verdict=violation ;;
          *) verdict=conformant ;;
        esac
        break
        ;;
      *) echo "$status" >&2; exit 1 ;;
    esac
    [[ "$attempt" -lt 120 ]] || { echo "hosted job timed out" >&2; exit 1; }
  done
done
{
  printf 'verdict=%s\n' "$verdict"
  printf 'run-id=%s\n' "$(IFS=,; echo "${run_ids[*]}")"
  printf 'dashboard-url=%s\n' "$dashboard_url"
} >>"$GITHUB_OUTPUT"
