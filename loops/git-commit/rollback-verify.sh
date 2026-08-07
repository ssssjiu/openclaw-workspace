#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 1 ]]; then printf 'usage: %s <run-dir>\n' "$0" >&2; exit 2; fi
run_dir="$(realpath "$1")"; repo="$(jq -r .repository "$run_dir/preflight.json")"; original="$(jq -r .commitHash "$run_dir/commit.json")"; revert_hash="$(jq -r .revertCommitHash "$run_dir/rollback.json")"
scope="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"; repo="$(realpath "$repo" 2>/dev/null || true)"
[[ "$repo" == "$scope" || "$repo" == "$scope"/* ]] && [[ -d "$repo/.git" ]] || { printf '%s\n' 'BLOCKED_SCOPE: repository outside approved workspace' >&2; exit 2; }
[[ "$(git -C "$repo" rev-parse HEAD)" == "$revert_hash" ]] || { printf '%s\n' 'NEEDS_WORK: HEAD does not match revert commit' >&2; exit 1; }
git -C "$repo" diff-tree --no-commit-id --name-only -r "$revert_hash" | grep -Fx 'fixture.txt' >/dev/null || { printf '%s\n' 'NEEDS_WORK: revert commit changed unexpected files' >&2; exit 1; }
git -C "$repo" show --check --oneline "$revert_hash" >/dev/null || { printf '%s\n' 'NEEDS_WORK: revert commit check failed' >&2; exit 1; }
jq -n --arg original "$original" --arg revert "$revert_hash" '{status:"ROLLBACK_VERIFY_PASS",originalCommitHash:$original,revertCommitHash:$revert,checks:[{criterion:"HEAD equals revert commit",result:"pass"},{criterion:"revert changed only approved file",result:"pass"},{criterion:"revert commit check passes",result:"pass"}],remoteOperation:false}' | tee "$run_dir/rollback-verification.json"
