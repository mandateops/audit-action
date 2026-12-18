#!/usr/bin/env bash
# Installs a pinned mandateops CLI on the runner and puts it on the PATH.
# The archive's SHA-256 must match the sha256 input or the checksum file
# shipped with this action for that version; anything else stops here. Each
# job unpacks a fresh copy from the verified archive and trusts no cache.
set -euo pipefail
# shellcheck source=/dev/null
source "${ACTION_PATH:?}/../lib/common.sh"

version="${INPUT_VERSION:-}"
[[ "$version" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]] || fail "version must be an exact X.Y.Z"

case "${RUNNER_OS:-$(uname -s)}" in
  Linux) os=linux ;;
  macOS | Darwin) os=darwin ;;
  *) fail "mandateops has builds for Linux and macOS only" ;;
esac
case "${RUNNER_ARCH:-$(uname -m)}" in
  X64 | x86_64 | amd64) arch=amd64 ;;
  ARM64 | arm64 | aarch64) arch=arm64 ;;
  *) fail "no mandateops build for this runner's architecture" ;;
esac
tarball="audit-lab-$os-$arch.tar.gz"

expected="${INPUT_SHA256:-}"
if [[ -z "$expected" && -f "$ACTION_PATH/checksums/$version.txt" ]]; then
  expected="$(awk -v name="$tarball" '$2 == name || $2 == "*" name { print $1 }' \
    "$ACTION_PATH/checksums/$version.txt")"
fi
[[ "$expected" =~ ^[0-9a-f]{64}$ ]] ||
  fail "no checksum for $tarball $version: pass sha256 or use an action version that ships one"

work="$(mktemp -d "${RUNNER_TEMP:-/tmp}/mandateops-setup.XXXXXX")"
archive="${work:?}/${tarball:?}"
if [[ -n "${INPUT_ARCHIVE:-}" ]]; then
  cp -- "$INPUT_ARCHIVE" "$archive"
else
  url="${INPUT_RELEASE_URL:-$MANDATEOPS_RELEASE_URL_DEFAULT}"
  url="${url//\{version\}/$version}"
  url="${url//\{file\}/$tarball}"
  [[ "$url" == https://* ]] || fail "release-url must use https"
  curl --fail --silent --show-error --location --proto '=https' --tlsv1.2 \
    --retry "$MANDATEOPS_DOWNLOAD_ATTEMPTS" --output "$archive" -- "$url" ||
    fail "could not download $tarball"
fi
actual="$(sha256_of "$archive")"
[[ "$actual" == "$expected" ]] || fail "$tarball checksum mismatch: expected $expected, got $actual"

tar -xzf "$archive" -C "$work"
binary="$work/audit-lab/bin/mandateops"
installed="$("$binary" version)"
[[ "$installed" == "$version" ]] || fail "the archive holds mandateops $installed, not $version"

echo "$work/audit-lab/bin" >>"${GITHUB_PATH:?}"
output version "$installed"
output path "$binary"
echo "mandateops $installed ($actual)"
