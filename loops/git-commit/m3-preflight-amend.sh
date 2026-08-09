#!/usr/bin/env bash
set -u -o pipefail
base="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; run_dir="$base/runs/$(date -u +%Y%m%dT%H%M%SZ)-amend"
mkdir -p "$run_dir"; bash "$base/preflight-amend.sh" "$1" "$2" "$run_dir" >/dev/null || exit $?
jq --arg runDir "$run_dir" '. + {runDir:$runDir}' "$run_dir/preflight.json" | tee "$run_dir/preflight-packet.json"
