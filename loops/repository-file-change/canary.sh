#!/usr/bin/env bash
set -u -o pipefail
packet="$(cat)"
run_dir="$(printf '%s' "$packet" | jq -r '.runDir // empty')"
[[ -d "$run_dir" && -f "$run_dir/preflight.json" ]] || { printf '%s\n' 'BLOCKED_PACKET: repository preflight run missing' >&2; exit 2; }
jq -e '.status == "PREFLIGHT_PASS" and (.changedFiles|type=="array") and (.patchSha256|type=="string")' "$run_dir/preflight.json" >/dev/null || { printf '%s\n' 'BLOCKED_PACKET: repository preflight contract invalid' >&2; exit 2; }
repo="$(jq -r '.repository // empty' "$run_dir/preflight.json")"
before_sha="$(jq -r '.beforeDiffSha256 // empty' "$run_dir/preflight.json")"
scope="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
repo="$(realpath "$repo" 2>/dev/null || true)"
[[ "$repo" == "$scope" || "$repo" == "$scope"/* ]] && [[ -d "$repo/.git" ]] || { printf '%s\n' 'BLOCKED_SCOPE: repository outside approved workspace' >&2; exit 2; }
current_sha="$(git -C "$repo" diff --binary | sha256sum | awk '{print $1}')"
[[ -n "$before_sha" && "$current_sha" == "$before_sha" ]] || { printf '%s\n' 'BLOCKED_TOCTOU: repository changed after preflight' >&2; exit 2; }
jq -n --arg runId "$(jq -r .runId "$run_dir/preflight.json")" --arg runDir "$run_dir" --arg patchSha256 "$(jq -r .patchSha256 "$run_dir/preflight.json")" --argjson changedFiles "$(jq -c .changedFiles "$run_dir/preflight.json")" '{status:"CANARY_PASS",runId:$runId,runDir:$runDir,patchSha256:$patchSha256,changedFiles:$changedFiles,mutation:false,sideEffects:["no Git index or worktree mutation"]}' | tee "$run_dir/canary.json"
