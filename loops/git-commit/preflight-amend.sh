#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 3 ]]; then printf 'usage: %s <repo> <new-commit-message> <run-dir>\n' "$0" >&2; exit 2; fi
workspace_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
"$workspace_root/verification/require-agent-graph.sh" "${OPENCLAW_GRAPH_ID:-}" "${OPENCLAW_EVALUATOR_SESSION_KEY:-}" >/dev/null || exit 2
repo="$(realpath "$1")"; message="$2"; run_dir="$(realpath -m "$3")"; scope="$workspace_root"
[[ "$repo" == "$scope" || "$repo" == "$scope"/* ]] || { printf '%s\n' 'BLOCKED_SCOPE: repository outside approved workspace' >&2; exit 2; }
[[ -d "$repo/.git" ]] || { printf '%s\n' 'BLOCKED_REPOSITORY: not a Git worktree' >&2; exit 2; }
[[ -n "$message" && "$message" != *$'\n'* ]] || { printf '%s\n' 'BLOCKED_MESSAGE: commit message must be non-empty and single-line' >&2; exit 2; }
# Amend must only ever change the HEAD commit's message, never its tree, so
# both the index and worktree must already be clean before it can run.
[[ -z "$(git -C "$repo" diff --cached --name-only)" ]] || { printf '%s\n' 'BLOCKED_INDEX: staged changes present; amend must not alter tree' >&2; exit 2; }
[[ -z "$(git -C "$repo" diff --name-only)" ]] || { printf '%s\n' 'BLOCKED_WORKTREE: unstaged changes present' >&2; exit 2; }
branch="$(git -C "$repo" branch --show-current)"; [[ -n "$branch" && "$branch" != detached ]] || { printf '%s\n' 'BLOCKED_BRANCH: detached HEAD or empty branch' >&2; exit 2; }
mkdir -p "$run_dir"
head_sha="$(git -C "$repo" rev-parse HEAD)"
tree_sha="$(git -C "$repo" rev-parse HEAD^{tree})"
staged_diff_sha="$(git -C "$repo" diff --cached --binary | sha256sum | awk '{print $1}')"
old_message="$(git -C "$repo" log -1 --format=%s "$head_sha")"
jq -n \
  --arg adapter git-commit-amend \
  --arg repo "$repo" \
  --arg branch "$branch" \
  --arg message "$message" \
  --arg oldMessage "$old_message" \
  --arg headSha "$head_sha" \
  --arg treeSha "$tree_sha" \
  --arg stagedDiffSha256 "$staged_diff_sha" \
  '{status:"PREFLIGHT_AMEND_PASS",adapter:$adapter,repository:$repo,branch:$branch,commitMessage:$message,previousCommitMessage:$oldMessage,expectedHeadSha:$headSha,expectedTreeSha:$treeSha,stagedDiffSha256:$stagedDiffSha256,allowedEffects:["amend HEAD commit message only; tree must stay identical"],forbiddenEffects:["push","pull-request","deploy","delete","restart","credential-change","tree change","amend a non-HEAD commit"]}' \
  | tee "$run_dir/preflight.json"
