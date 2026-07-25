#!/usr/bin/env bash
set -u -o pipefail
enabled="$(printenv OPENCLAW_ENABLE_EXTERNAL_DELIVERY 2>/dev/null || true)"; [[ "$enabled" == "1" ]] || { echo 'BLOCKED_EXTERNAL_DELIVERY' >&2; exit 2; }
[[ $# -eq 1 ]] || exit 2
run_dir="$(realpath "$1")"; [[ "$(jq -r .status "$run_dir/identity.json" 2>/dev/null)" == "IDENTITY_PASS" ]] || { echo 'BLOCKED_IDENTITY' >&2; exit 2; }
head="$(jq -r .headBranch "$run_dir/preflight.json")"; base="$(jq -r .baseBranch "$run_dir/preflight.json")"; title="$(jq -r .title "$run_dir/preflight.json")"; body="$(jq -r .bodyFile "$run_dir/preflight.json")"
url="$(gh pr create --repo ssssjiu/openclaw-workspace --head "$head" --base "$base" --title "$title" --body-file "$body")" || { echo 'PR_CREATE_FAILED' >&2; exit 1; }
jq -n --arg url "$url" --arg head "$head" --arg base "$base" '{status:"CREATE_PASS",url:$url,headBranch:$head,baseBranch:$base,merged:false,externalEffect:true}' | tee "$run_dir/create.json"
