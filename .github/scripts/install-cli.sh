#!/usr/bin/env bash
set -euo pipefail

version="${CLI_VERSION:?}"
integrity="${CLI_INTEGRITY:?}"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "CLI_VERSION must be an exact X.Y.Z" >&2; exit 1; }
[[ "$integrity" =~ ^sha512-[A-Za-z0-9+/]+={0,2}$ ]] || { echo "CLI_INTEGRITY must be an npm sha512 integrity value" >&2; exit 1; }
work="$(mktemp -d "${RUNNER_TEMP:-/tmp}/mandateops-cli.XXXXXX")"
trap 'rm -rf "${work:?}"' EXIT
cd "$work"
npm pack --ignore-scripts --silent "@mandateops/cli@$version" >/dev/null
tarball="$(find . -maxdepth 1 -type f -name '*.tgz' -print -quit)"
[[ -n "$tarball" ]] || { echo "npm did not produce a package" >&2; exit 1; }
expected="${integrity#sha512-}"
actual="$(openssl dgst -sha512 -binary "$tarball" | openssl base64 -A)"
[[ "$actual" == "$expected" ]] || { echo "npm package integrity mismatch" >&2; exit 1; }
npm install --global --ignore-scripts --no-audit --no-fund "$PWD/$tarball" >/dev/null
# A release build reports its version followed by its 12-character build id.
installed="$(mandateops version)"
[[ "$installed" =~ ^${version//./\\.}( \(build [0-9a-f]{12}\)|-[0-9a-f]{12})?$ ]] || { echo "installed CLI version $installed does not match $version" >&2; exit 1; }
echo "mandateops $version installed from an integrity-verified npm package"
