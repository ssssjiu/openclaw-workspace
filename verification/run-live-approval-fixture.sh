#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
exec bash "$root/verification/run-live-authority-fixture.sh" approval "${1:-/tmp/openclaw-approval-fixture}"
