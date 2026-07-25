#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 4 ]]; then printf 'usage: %s <repo> <remote> <branch> <run-dir>\n' "$0" >&2; exit 2; fi
workspace_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
"$workspace_root/verification/require-agent-graph.sh" "${OPENCLAW_GRAPH_ID:-}" "${OPENCLAW_EVALUATOR_SESSION_KEY:-}" >/dev/null || exit 2
repo="$(realpath "$1")"; remote="$2"; branch="$3"; run_dir="$(realpath -m "$4")"; scope="/home/ssssjiu/.openclaw/workspace"
[[ "$repo" == "$scope" || "$repo" == "$scope"/* ]] || { printf '%s\n' 'BLOCKED_SCOPE: repository outside approved workspace' >&2; exit 2; }
[[ -d "$repo/.git" ]] || { printf '%s\n' 'BLOCKED_REPOSITORY: not a Git worktree' >&2; exit 2; }
git -C "$repo" remote get-url "$remote" >/dev/null 2>&1 || { printf '%s\n' 'BLOCKED_REMOTE: named remote is not configured' >&2; exit 2; }
[[ "$(git -C "$repo" branch --show-current)" == "$branch" ]] || { printf '%s\n' 'BLOCKED_BRANCH: current branch mismatch' >&2; exit 2; }
[[ -z "$(git -C "$repo" status --porcelain=v1)" ]] || { printf '%s\n' 'BLOCKED_WORKTREE: worktree must be clean before push' >&2; exit 2; }
commit="$(git -C "$repo" rev-parse HEAD)"; remote_url="$(git -C "$repo" remote get-url "$remote")"; criteria="$workspace_root/loops/git-push/criteria.json"; mkdir -p "$run_dir"
jq -e --arg url "$remote_url" '(.allowedRemoteUrls|index($url)) != null and .destinationClass == "personal"' "$criteria" >/dev/null || { printf '%s\n' 'BLOCKED_DESTINATION: remote is not in the personal allowlist' >&2; exit 2; }
jq -n --arg adapter git-push --arg repo "$repo" --arg remote "$remote" --arg remoteUrl "$remote_url" --arg branch "$branch" --arg commit "$commit" --arg destinationClass "$(jq -r .destinationClass "$criteria")" '{status:"PREFLIGHT_PASS",adapter:$adapter,repository:$repo,remote:$remote,remoteUrl:$remoteUrl,branch:$branch,commit:$commit,destinationClass:$destinationClass,force:false,allowedEffects:["update only the named personal remote branch to the exact commit"],forbiddenEffects:["force-push","pull-request","deploy","delete","restart","credential-change"]}' | tee "$run_dir/preflight.json"
