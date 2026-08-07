#!/usr/bin/env bash
set -u -o pipefail
[[ "${OPENCLAW_ENABLE_EXTERNAL_DELIVERY:-0}" == "1" ]] || { printf '%s\n' 'BLOCKED_EXTERNAL_DELIVERY: git-push is disabled by default' >&2; exit 2; }
if [[ $# -ne 1 ]]; then printf 'usage: %s <run-dir>\n' "$0" >&2; exit 2; fi
run_dir="$(realpath "$1")"; repo="$(jq -r .repository "$run_dir/preflight.json")"; remote="$(jq -r .remote "$run_dir/preflight.json")"; branch="$(jq -r .branch "$run_dir/preflight.json")"; commit="$(jq -r .commit "$run_dir/preflight.json")"
scope="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"; repo="$(realpath "$repo" 2>/dev/null || true)"
[[ "$repo" == "$scope" || "$repo" == "$scope"/* ]] && [[ -d "$repo/.git" ]] || { printf '%s\n' 'BLOCKED_SCOPE: repository outside approved workspace' >&2; exit 2; }
git -C "$repo" remote get-url "$remote" >/dev/null 2>&1 || { printf '%s\n' 'BLOCKED_REMOTE: named remote is not configured' >&2; exit 2; }
[[ "$commit" =~ ^[0-9a-f]{40}$ && "$(git -C "$repo" rev-parse "$commit" 2>/dev/null || true)" == "$commit" ]] || { printf '%s\n' 'BLOCKED_COMMIT: approved commit is not present locally' >&2; exit 2; }
[[ "$(jq -r .force "$run_dir/preflight.json")" == false ]] || { printf '%s\n' 'BLOCKED_POLICY: force push is forbidden' >&2; exit 2; }
[[ "$(jq -r '.status // empty' "$run_dir/identity.json" 2>/dev/null)" == "IDENTITY_PASS" ]] || { printf '%s\n' 'BLOCKED_IDENTITY: Gateway-verified push identity missing' >&2; exit 2; }
[[ "$(jq -r '.assertionPayload|fromjson|.destinationClass // empty' "$run_dir/identity.json" 2>/dev/null)" == "personal" ]] || { printf '%s\n' 'BLOCKED_DESTINATION: personal destination binding missing' >&2; exit 2; }
git -C "$repo" push "$remote" "$commit:refs/heads/$branch" >/dev/null || { printf '%s\n' 'PUSH_FAILED: remote operation failed' >&2; exit 1; }
jq -n --arg remote "$remote" --arg branch "$branch" --arg commit "$commit" '{status:"PUSH_PASS",remote:$remote,branch:$branch,commit:$commit,force:false,externalEffect:true}' | tee "$run_dir/push.json"
