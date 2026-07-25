#!/usr/bin/env bash
set -u -o pipefail
[[ $# -eq 1 ]] || exit 2
run_dir="$(realpath "$1")"; url="$(jq -r .url "$run_dir/create.json")"; data="$(gh pr view "$url" --json url,state,headRefName,baseRefName 2>/dev/null)" || exit 1
jq -e --arg head "$(jq -r .head "$run_dir/preflight.json")" --arg base "$(jq -r .base "$run_dir/preflight.json")" '.state=="OPEN" and .headRefName==$head and .baseRefName==$base' <<<"$data" >/dev/null || exit 1
jq -n --arg url "$url" '{status:"VERIFY_PASS",url:$url,merge:false,deploy:false}' | tee "$run_dir/verification.json"
