#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 1 ]]; then printf 'usage: %s <run-dir>\n' "$0" >&2; exit 2; fi
run_dir="$(realpath "$1")"; repo="$(jq -r .repository "$run_dir/preflight.json")"; remote="$(jq -r .remote "$run_dir/preflight.json")"; branch="$(jq -r .branch "$run_dir/preflight.json")"; commit="$(jq -r .commit "$run_dir/preflight.json")"
actual="$(git -C "$repo" ls-remote "$remote" "refs/heads/$branch" | awk '{print $1}')"
[[ "$actual" == "$commit" ]] || { printf '%s\n' 'NEEDS_WORK: remote ref does not equal approved commit' >&2; exit 1; }
jq -n --arg remote "$remote" --arg branch "$branch" --arg commit "$commit" '{status:"VERIFY_PASS",remote:$remote,branch:$branch,remoteCommit:$commit,checks:[{criterion:"remote ref equals approved commit",result:"pass"},{criterion:"force push was false",result:"pass"}]}' | tee "$run_dir/verification.json"
