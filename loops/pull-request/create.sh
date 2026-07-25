#!/usr/bin/env bash
set -u -o pipefail
[[ "${OPENCLAW_ENABLE_EXTERNAL_DELIVERY:-0}" == 1 && $# -eq 1 ]] || { printf '%s\n' 'BLOCKED_EXTERNAL_DELIVERY' >&2; exit 2; }
run_dir="$(realpath "$1")"; repo="$(jq -r .repository "$run_dir/preflight.json")"; base="$(jq -r .base "$run_dir/preflight.json")"; head="$(jq -r .head "$run_dir/preflight.json")"; title="$(jq -r .title "$run_dir/preflight.json")"; url="$(cd "$repo" && gh pr create --base "$base" --head "$head" --title "$title" --body "Approval-bound PR for commit $(jq -r .commit "$run_dir/preflight.json")." 2>/dev/null)" || exit 1
jq -n --arg url "$url" --arg base "$base" --arg head "$head" '{status:"PR_CREATE_PASS",url:$url,base:$base,head:$head,merge:false,deploy:false}' | tee "$run_dir/create.json"
