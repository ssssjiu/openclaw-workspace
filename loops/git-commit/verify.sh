#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 1 ]]; then printf 'usage: %s <run-dir>\n' "$0" >&2; exit 2; fi
run_dir="$(realpath "$1")"; repo="$(jq -r .repository "$run_dir/preflight.json")"; hash="$(jq -r .commitHash "$run_dir/commit.json")"
scope="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"; repo="$(realpath "$repo" 2>/dev/null || true)"
[[ "$repo" == "$scope" || "$repo" == "$scope"/* ]] && [[ -d "$repo/.git" ]] || { printf '%s\n' 'BLOCKED_SCOPE: repository outside approved workspace' >&2; exit 2; }
[[ "$(git -C "$repo" rev-parse HEAD)" == "$hash" ]] || { printf '%s\n' 'NEEDS_WORK: HEAD does not match approved commit' >&2; exit 1; }
[[ -z "$(git -C "$repo" status --porcelain=v1)" ]] || { printf '%s\n' 'NEEDS_WORK: worktree not clean after commit' >&2; exit 1; }
git -C "$repo" show --check --oneline "$hash" >/dev/null || { printf '%s\n' 'NEEDS_WORK: commit check failed' >&2; exit 1; }
jq -n --arg repo "$repo" --arg hash "$hash" '{status:"VERIFY_PASS",repository:$repo,commitHash:$hash,checks:[{criterion:"HEAD equals approved commit",result:"pass"},{criterion:"worktree is clean",result:"pass"},{criterion:"commit check passes",result:"pass"}],externalEffects:["push not performed","PR not created","deployment not performed"]}' | tee "$run_dir/verification.json"
