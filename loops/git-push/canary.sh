#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 1 ]]; then printf 'usage: %s <run-dir>\n' "$0" >&2; exit 2; fi
run_dir="$(realpath "$1")"; repo="$(jq -r .repository "$run_dir/preflight.json")"; commit="$(jq -r .commit "$run_dir/preflight.json")"
[[ "$(git -C "$repo" rev-parse HEAD)" == "$commit" ]] || { printf '%s\n' 'BLOCKED_PACKET: HEAD changed after preflight' >&2; exit 2; }
jq -n --arg remote "$(jq -r .remote "$run_dir/preflight.json")" --arg branch "$(jq -r .branch "$run_dir/preflight.json")" --arg commit "$commit" '{status:"CANARY_PASS",remote:$remote,branch:$branch,commit:$commit,force:false,networkMutation:false}' | tee "$run_dir/canary.json"
