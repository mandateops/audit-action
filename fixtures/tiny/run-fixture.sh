#!/usr/bin/env bash
set -euo pipefail

cp -R "${GITHUB_WORKSPACE:?}/fixtures/tiny/verified-run" "${MANDATEOPS_RUNS_DIR:?}/tiny-fixture"
