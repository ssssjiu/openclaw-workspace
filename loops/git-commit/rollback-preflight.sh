#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 1 ]]; then printf 'usage: %s <run-dir>\n' "$0" >&2; exit 2; fi
run_dir="$(realpath "$1")"; repo="$(jq -r .repository "$run_dir/preflight.json")"; hash="$(jq -r .commitHash "$run_dir/commit.json")"
scope="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"; repo="$(realpath "$repo" 2>/dev/null || true)"
[[ "$repo" == "$scope" || "$repo" == "$scope"/* ]] && [[ -d "$repo/.git" ]] || { printf '%s\n' 'BLOCKED_SCOPE: repository outside approved workspace' >&2; exit 2; }
current="$(git -C "$repo" rev-parse HEAD)"
[[ "$current" == "$hash" ]] || { printf '%s\n' 'BLOCKED_ROLLBACK: HEAD is not the approved commit' >&2; exit 2; }
jq -n --arg runDir "$run_dir" --arg repo "$repo" --arg hash "$hash" --arg branch "$(git -C "$repo" branch --show-current)" '{status:"ROLLBACK_PREFLIGHT_PASS",runDir:$runDir,repository:$repo,branch:$branch,originalCommitHash:$hash,remoteOperation:false,forceReset:false,plannedEffect:"create one local revert commit"}' | tee "$run_dir/rollback-preflight.json"
