#!/usr/bin/env bash
set -euo pipefail

workspace="$(cd "${GITHUB_WORKSPACE:?}" && pwd -P)"
compose_file="${COMPOSE_FILE:-}"
start_command="${START_COMMAND:-}"
if [[ -n "$compose_file" ]]; then
  compose_path="$(cd "$workspace" && cd "$(dirname "$compose_file")" && pwd -P)/$(basename "$compose_file")"
  [[ -f "$compose_path" ]] || { echo "compose-file does not exist" >&2; exit 1; }
  [[ "$compose_path" == "$workspace"/* ]] || { echo "compose-file must be inside the workspace" >&2; exit 1; }
  docker compose -f "$compose_path" up -d --wait
fi
if [[ -n "$start_command" ]]; then
  (cd "$workspace" && bash -euo pipefail -c "$start_command")
fi
