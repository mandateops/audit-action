#!/usr/bin/env bash
# Helpers shared by the mandateops actions. Sourced, never run.
# shellcheck source=/dev/null
source "$(dirname "${BASH_SOURCE[0]}")/defaults.env"

# Escapes text for a workflow command (annotation) message.
command_text() {
  sed -e 's/%/%25/g' -e 's/\r/%0D/g' | sed -e ':a' -e 'N' -e '$!ba' -e 's/\n/%0A/g'
}

# Fails the step with a GitHub error annotation; the text is escaped.
fail() {
  echo "::error title=mandateops::$(printf '%s' "$*" | command_text)" >&2
  exit 1
}

# Writes name=value to the step's outputs; values never hold a newline.
output() {
  [[ "$2" != *$'\n'* ]] || fail "output $1 would hold a newline"
  echo "$1=$2" >>"${GITHUB_OUTPUT:?}"
}

# Escapes text taken from run records before it reaches Markdown.
markdown_text() {
  sed -e 's/[\\`*_{}<>|#\[\]]/\\&/g' -e 's/\r//g' | tr '\n' ' '
}

# The SHA-256 of a file, with whichever tool the runner has.
sha256_of() {
  if command -v sha256sum >/dev/null; then
    sha256sum -- "$1" | cut -d' ' -f1
  else
    shasum -a 256 -- "$1" | cut -d' ' -f1
  fi
}
