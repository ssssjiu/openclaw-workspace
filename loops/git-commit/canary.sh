#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 1 ]]; then printf 'usage: %s <run-dir>\n' "$0" >&2; exit 2; fi
run_dir="$(realpath "$1")"; repo="$(jq -r .repository "$run_dir/preflight.json")"
scope="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"; repo="$(realpath "$repo" 2>/dev/null || true)"
[[ "$repo" == "$scope" || "$repo" == "$scope"/* ]] && [[ -d "$repo/.git" ]] || { printf '%s\n' 'BLOCKED_SCOPE: repository outside approved workspace' >&2; exit 2; }
jq -e '.status=="PREFLIGHT_PASS" and (.changedFiles|length)>0 and (.commitMessage|length)>0' "$run_dir/preflight.json" >/dev/null || { printf '%s\n' 'BLOCKED_PACKET: invalid commit preflight' >&2; exit 2; }
scope_sha="$(jq -cS '{adapter,repository,branch,commitMessage,stagedDiffSha256,changedFiles}' "$run_dir/preflight.json" | sha256sum | awk '{print $1}')"
identity_scope="$(jq -r 'if .source == "gateway_verified" then (.assertionPayload | fromjson) as $payload | if $payload.adapter == "git-commit" then ($payload.scopeSha256 // "") else "" end else "" end' "$run_dir/identity.json" 2>/dev/null || true)"
[[ "$identity_scope" == "$scope_sha" ]] || { printf '%s\n' 'BLOCKED_IDENTITY_SCOPE: approval identity is not bound to current Git commit scope' >&2; exit 2; }
current="$(git -C "$repo" diff --cached --binary | sha256sum | awk '{print $1}')"
jq -e --arg sha "$current" '.stagedDiffSha256==$sha' "$run_dir/preflight.json" >/dev/null || { printf '%s\n' 'BLOCKED_PACKET: staged diff changed after preflight' >&2; exit 2; }
jq -n --arg repo "$repo" --arg branch "$(jq -r .branch "$run_dir/preflight.json")" --arg message "$(jq -r .commitMessage "$run_dir/preflight.json")" --arg diffSha256 "$current" '{status:"CANARY_PASS",repository:$repo,branch:$branch,commitMessage:$message,stagedDiffSha256:$diffSha256,mutation:false,sideEffects:["no commit, push, or remote operation"]}' | tee "$run_dir/canary.json"
