#!/usr/bin/env bash
set -u -o pipefail
[[ $# -eq 1 ]] || exit 2
run_dir="$(realpath "$1")"; url="$(jq -r .url "$run_dir/create.json")"; number="$(printf '%s' "$url" | sed -n 's#.*/pull/##p')"; json="$(gh api "repos/ssssjiu/openclaw-workspace/pulls/$number")" || { echo 'PR_LOOKUP_FAILED' >&2; exit 1; }
expected="$(jq -r .commit "$run_dir/preflight.json")"; actual_head="$(jq -r .head.sha <<<"$json")"; actual_base="$(jq -r .base.ref <<<"$json")"; merged="$(jq -r .merged <<<"$json")"
[[ "$actual_head" == "$expected" && "$actual_base" == "$(jq -r .baseBranch "$run_dir/preflight.json")" && "$merged" == false ]] || { echo 'PR_VERIFY_FAILED' >&2; exit 1; }
jq -n --arg url "$url" --arg commit "$actual_head" '{status:"VERIFY_PASS",url:$url,commit:$commit,merged:false,checks:[{criterion:"head commit matches approved commit",result:"pass"},{criterion:"base branch matches approved base",result:"pass"},{criterion:"PR remains unmerged",result:"pass"}]}' | tee "$run_dir/verification.json"
