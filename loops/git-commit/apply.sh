#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 1 ]]; then printf 'usage: %s <run-dir>\n' "$0" >&2; exit 2; fi
run_dir="$(realpath "$1")"; repo="$(jq -r .repository "$run_dir/preflight.json")"; message="$(jq -r .commitMessage "$run_dir/preflight.json")"
scope="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"; repo="$(realpath "$repo" 2>/dev/null || true)"
[[ "$repo" == "$scope" || "$repo" == "$scope"/* ]] && [[ -d "$repo/.git" ]] || { printf '%s\n' 'BLOCKED_SCOPE: repository outside approved workspace' >&2; exit 2; }
[[ -f "$run_dir/canary.json" ]] || { printf '%s\n' 'BLOCKED_CANARY: canary artifact missing' >&2; exit 2; }
current="$(git -C "$repo" diff --cached --binary | sha256sum | awk '{print $1}')"; expected="$(jq -r .stagedDiffSha256 "$run_dir/preflight.json")"
[[ "$current" == "$expected" ]] || { printf '%s\n' 'BLOCKED_PACKET: staged diff changed before commit' >&2; exit 2; }
git -C "$repo" commit --no-verify -m "$message" >/dev/null || { printf '%s\n' 'COMMIT_FAILED: local commit failed' >&2; exit 1; }
hash="$(git -C "$repo" rev-parse HEAD)"; parent="$(git -C "$repo" rev-parse HEAD^ 2>/dev/null || true)"
jq -n --arg repo "$repo" --arg branch "$(jq -r .branch "$run_dir/preflight.json")" --arg message "$message" --arg commitHash "$hash" --arg parentHash "$parent" '{status:"COMMIT_PASS",repository:$repo,branch:$branch,commitMessage:$message,commitHash:$commitHash,parentHash:$parentHash,remoteOperation:false,sideEffects:["one local commit created; no push"]}' | tee "$run_dir/commit.json"
