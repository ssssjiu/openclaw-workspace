#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 1 ]]; then printf 'usage: %s <run-dir>\n' "$0" >&2; exit 2; fi
run_dir="$(realpath "$1")"; repo="$(jq -r .repository "$run_dir/preflight.json")"
scope="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"; repo="$(realpath "$repo" 2>/dev/null || true)"
[[ "$repo" == "$scope" || "$repo" == "$scope"/* ]] && [[ -d "$repo/.git" ]] || { printf '%s\n' 'BLOCKED_SCOPE: repository outside approved workspace' >&2; exit 2; }
jq -e '.status=="PREFLIGHT_AMEND_PASS" and (.commitMessage|length)>0 and (.expectedHeadSha|length)>0' "$run_dir/preflight.json" >/dev/null || { printf '%s\n' 'BLOCKED_PACKET: invalid amend preflight' >&2; exit 2; }
scope_sha="$(jq -cS '{adapter,repository,branch,commitMessage,expectedHeadSha,expectedTreeSha}' "$run_dir/preflight.json" | sha256sum | awk '{print $1}')"
identity_scope="$(jq -r 'if .source == "gateway_verified" then (.assertionPayload | fromjson) as $payload | if $payload.adapter == "git-commit-amend" then ($payload.scopeSha256 // "") else "" end else "" end' "$run_dir/identity.json" 2>/dev/null || true)"
[[ "$identity_scope" == "$scope_sha" ]] || { printf '%s\n' 'BLOCKED_IDENTITY_SCOPE: approval identity is not bound to current amend scope' >&2; exit 2; }
current_head="$(git -C "$repo" rev-parse HEAD)"
jq -e --arg h "$current_head" '.expectedHeadSha==$h' "$run_dir/preflight.json" >/dev/null || { printf '%s\n' 'BLOCKED_PACKET: HEAD moved since preflight' >&2; exit 2; }
[[ -z "$(git -C "$repo" diff --cached --name-only)" ]] || { printf '%s\n' 'BLOCKED_INDEX: staged changes present; amend must not alter tree' >&2; exit 2; }
[[ -z "$(git -C "$repo" diff --name-only)" ]] || { printf '%s\n' 'BLOCKED_WORKTREE: unstaged changes present' >&2; exit 2; }
jq -n --arg repo "$repo" --arg branch "$(jq -r .branch "$run_dir/preflight.json")" --arg message "$(jq -r .commitMessage "$run_dir/preflight.json")" --arg headSha "$current_head" '{status:"CANARY_AMEND_PASS",repository:$repo,branch:$branch,commitMessage:$message,expectedHeadSha:$headSha,mutation:false,sideEffects:["no commit, push, or remote operation"]}' | tee "$run_dir/canary.json"
