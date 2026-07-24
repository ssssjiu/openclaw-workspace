#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 3 ]]; then printf 'usage: %s <repo> <commit-message> <run-dir>\n' "$0" >&2; exit 2; fi
workspace_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
"$workspace_root/verification/require-agent-graph.sh" "${OPENCLAW_GRAPH_ID:-}" "${OPENCLAW_EVALUATOR_SESSION_KEY:-}" >/dev/null || exit 2
repo="$(realpath "$1")"; message="$2"; run_dir="$(realpath -m "$3")"; scope="/home/ssssjiu/.openclaw/workspace"
[[ "$repo" == "$scope" || "$repo" == "$scope"/* ]] || { printf '%s\n' 'BLOCKED_SCOPE: repository outside approved workspace' >&2; exit 2; }
[[ -d "$repo/.git" ]] || { printf '%s\n' 'BLOCKED_REPOSITORY: not a Git worktree' >&2; exit 2; }
[[ -n "$message" && "$message" != *$'\n'* ]] || { printf '%s\n' 'BLOCKED_MESSAGE: commit message must be non-empty and single-line' >&2; exit 2; }
[[ -n "$(git -C "$repo" diff --cached --name-only)" ]] || { printf '%s\n' 'BLOCKED_INDEX: no staged change; commit workflow never stages files' >&2; exit 2; }
[[ -z "$(git -C "$repo" diff --name-only)" ]] || { printf '%s\n' 'BLOCKED_WORKTREE: unstaged changes present' >&2; exit 2; }
branch="$(git -C "$repo" branch --show-current)"; [[ -n "$branch" && "$branch" != detached ]] || { printf '%s\n' 'BLOCKED_BRANCH: detached HEAD or empty branch' >&2; exit 2; }
mkdir -p "$run_dir"
changed="$(git -C "$repo" diff --cached --name-only | jq -Rsc 'split("\n")|map(select(length>0))')"
diff_sha="$(git -C "$repo" diff --cached --binary | sha256sum | awk '{print $1}')"
jq -n --arg adapter git-commit --arg repo "$repo" --arg branch "$branch" --arg message "$message" --arg diffSha256 "$diff_sha" --argjson changedFiles "$changed" '{status:"PREFLIGHT_PASS",adapter:$adapter,repository:$repo,branch:$branch,commitMessage:$message,stagedDiffSha256:$diffSha256,changedFiles:$changedFiles,allowedEffects:["create one local commit only"],forbiddenEffects:["push","pull-request","deploy","delete","restart","credential-change"]}' | tee "$run_dir/preflight.json"
