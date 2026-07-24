#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 2 ]]; then printf 'usage: %s <repo> <patch-file>\n' "$0" >&2; exit 2; fi
base="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
run_id="$(date -u +%Y%m%dT%H%M%SZ)"
run_dir="$base/runs/l3-$run_id"
mkdir -p "$run_dir"
bash "$base/preflight.sh" "$1" "$2" "$run_dir" >/dev/null || exit $?
jq --arg runDir "$run_dir" '. + {runDir:$runDir}' "$run_dir/preflight.json" | tee "$run_dir/preflight-packet.json"
