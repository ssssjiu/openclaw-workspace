#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 1 ]]; then printf 'usage: %s <run-dir>\n' "$0" >&2; exit 2; fi
run_dir="$(realpath "$1")"; repo="$(jq -r .repository "$run_dir/preflight.json")"; message="$(jq -r .commitMessage "$run_dir/preflight.json")"; expected_head="$(jq -r .expectedHeadSha "$run_dir/preflight.json")"; expected_tree="$(jq -r .expectedTreeSha "$run_dir/preflight.json")"
scope="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"; repo="$(realpath "$repo" 2>/dev/null || true)"
[[ "$repo" == "$scope" || "$repo" == "$scope"/* ]] && [[ -d "$repo/.git" ]] || { printf '%s\n' 'BLOCKED_SCOPE: repository outside approved workspace' >&2; exit 2; }
[[ -f "$run_dir/canary.json" ]] || { printf '%s\n' 'BLOCKED_CANARY: canary artifact missing' >&2; exit 2; }
current_head="$(git -C "$repo" rev-parse HEAD)"
[[ "$current_head" == "$expected_head" ]] || { printf '%s\n' 'BLOCKED_PACKET: HEAD moved before amend' >&2; exit 2; }
[[ -z "$(git -C "$repo" diff --cached --name-only)" ]] || { printf '%s\n' 'BLOCKED_INDEX: staged changes present; refusing to amend' >&2; exit 2; }
git -C "$repo" commit --no-verify --amend -m "$message" >/dev/null || { printf '%s\n' 'AMEND_FAILED: local amend failed' >&2; exit 1; }
new_hash="$(git -C "$repo" rev-parse HEAD)"; new_tree="$(git -C "$repo" rev-parse HEAD^{tree})"
# The precondition above (clean index + clean worktree) already guarantees an
# --amend can never change the tree, but check it anyway: this is the one
# thing this whole flow exists to prevent, so it gets a hard verify, not just
# a trusted assumption.
[[ "$new_tree" == "$expected_tree" ]] || { printf '%s\n' 'BLOCKED_TREE_CHANGED: amend altered the tree; this must never happen' >&2; exit 1; }
jq -n --arg repo "$repo" --arg branch "$(jq -r .branch "$run_dir/preflight.json")" --arg message "$message" --arg commitHash "$new_hash" --arg previousCommitHash "$expected_head" '{status:"COMMIT_AMEND_PASS",repository:$repo,branch:$branch,commitMessage:$message,commitHash:$commitHash,previousCommitHash:$previousCommitHash,treeUnchanged:true,remoteOperation:false,sideEffects:["HEAD commit message amended; tree unchanged; no push"]}' | tee "$run_dir/commit.json"
