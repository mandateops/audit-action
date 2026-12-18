#!/usr/bin/env bash
# Writes the job summary and annotations from the summary file. Every value
# from a run record is treated as untrusted text and escaped.
set -euo pipefail
# shellcheck source=/dev/null
source "${ACTION_PATH:?}/../lib/common.sh"

summary="${SUMMARY:?}"
heading() {
  case "$1" in
    conformant) echo "Conformant" ;; violation) echo "Violation" ;;
    unknown) echo "Unknown" ;; operational_failure) echo "Operational failure" ;;
    *) echo "No run produced" ;;
  esac
}
worst="$(jq -r '.worst // "none"' "$summary")"
{
  echo "## mandateops: $(heading "$worst")"
  echo
  if [[ "$(jq '.runs | length' "$summary")" -gt 0 ]]; then
    echo "| Run | Result | CI passed | Assurance | Violated | Unresolved |"
    echo "| --- | --- | --- | --- | --- | --- |"
    jq -r '.runs[] | [.run_id, .class, (.ci_passed // "" | tostring), (.assurance // ""),
      (.violated | join(", ")), (.unresolved | join(", "))] | @tsv' "$summary" |
      while IFS=$'\t' read -r run class passed assurance violated unresolved; do
        cells=()
        for value in "$run" "$(heading "$class")" "$passed" "$assurance" "$violated" "$unresolved"; do
          cells+=("$(printf '%s' "$value" | markdown_text)")
        done
        printf '| %s | %s | %s | %s | %s | %s |\n' "${cells[@]}"
      done
    jq -r '.runs[] | select(.reason != null) | "\(.run_id): \(.reason)"' "$summary" |
      while IFS= read -r line; do echo; printf -- '- %s\n' "$(printf '%s' "$line" | markdown_text)"; done
  else
    echo "The test command made no run."
  fi
  echo
  [[ -z "${ARTIFACT_URL:-}" ]] || echo "Evidence: [run bundle](${ARTIFACT_URL})"
  echo "mandateops ${CLI_VERSION:-}"
} >>"${GITHUB_STEP_SUMMARY:?}"

jq -r '.runs[] | .run_id as $run | .violated[] | "\($run)\t\(.)"' "$summary" |
  while IFS=$'\t' read -r run property; do
    echo "::error title=mandateops violation::$(printf '%s: %s violated' "$run" "$property" | command_text)"
  done
jq -r '.runs[] | select(.class == "unknown" or .class == "operational_failure") | "\(.run_id)\t\(.class)"' "$summary" |
  while IFS=$'\t' read -r run class; do
    echo "::warning title=mandateops::$(printf '%s: %s' "$run" "$(heading "$class")" | command_text)"
  done
