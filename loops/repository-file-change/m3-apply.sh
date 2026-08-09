#!/usr/bin/env bash
set -u -o pipefail
packet="$(cat)"; run_dir="$(printf '%s' "$packet" | jq -r '.runDir // empty')"
[[ -f "$run_dir/canary.json" ]] || { printf '%s\n' 'BLOCKED_CANARY: canary artifact missing' >&2; exit 2; }
bash "$(dirname "${BASH_SOURCE[0]}")/apply.sh" "$run_dir" >/dev/null || exit $?
jq --arg runDir "$run_dir" '. + {runDir:$runDir}' "$run_dir/apply.json" | tee "$run_dir/apply-packet.json"
