#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 1 ]]; then printf 'usage: %s <run-dir>\n' "$0" >&2; exit 2; fi
run_dir="$(realpath "$1")"; repo="$(jq -r .repository "$run_dir/preflight.json")"; hash="$(jq -r .commitHash "$run_dir/commit.json")"
scope="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"; repo="$(realpath "$repo" 2>/dev/null || true)"
[[ "$repo" == "$scope" || "$repo" == "$scope"/* ]] && [[ -d "$repo/.git" ]] || { printf '%s\n' 'BLOCKED_SCOPE: repository outside approved workspace' >&2; exit 2; }
[[ "$(git -C "$repo" rev-parse HEAD)" == "$hash" ]] || { printf '%s\n' 'BLOCKED_ROLLBACK: HEAD is not the approved commit' >&2; exit 2; }
git -C "$repo" revert --no-edit "$hash" >/dev/null || { printf '%s\n' 'ROLLBACK_FAILED: revert commit failed' >&2; exit 1; }
revert_hash="$(git -C "$repo" rev-parse HEAD)"
jq -n --arg repo "$repo" --arg originalHash "$hash" --arg revertHash "$revert_hash" '{status:"ROLLBACK_PASS",repository:$repo,originalCommitHash:$originalHash,revertCommitHash:$revertHash,checks:[{criterion:"approved commit reverted without force reset",result:"pass"}],summary:"Rollback created a separate revert commit; force reset and remote operations were not used."}' | tee "$run_dir/rollback.json"
