#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
exec bash "$root/verification/run-live-functional-contract.sh" general "${1:-L1}" "${2:-/tmp/openclaw-general-${1:-L1}}"
