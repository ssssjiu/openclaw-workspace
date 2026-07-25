#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 5 ]]; then printf 'usage: %s <repo> <head-branch> <base-branch> <title> <body-file>\n' "$0" >&2; exit 2; fi
repo="$(realpath "$1")"; head="$2"; base="$3"; title="$4"; body_file="$(realpath "$5")"
root="$(cd "$(dirname "$0")/../.." && pwd)"; criteria="$root/loops/pull-request/criteria.json"; run_dir="$root/loops/pull-request/runs/$(date -u +%Y%m%dT%H%M%SZ)"; scope="/home/ssssjiu/.openclaw/workspace"
[[ "$repo" == "$scope" || "$repo" == "$scope"/* ]] || { echo 'BLOCKED_SCOPE' >&2; exit 2; }
[[ -d "$repo/.git" ]] || { echo 'BLOCKED_REPOSITORY' >&2; exit 2; }
[[ "$head" != "$base" && "$head" != master ]] || { echo 'BLOCKED_BRANCH' >&2; exit 2; }
[[ "$base" == "$(jq -r .baseBranch "$criteria")" ]] || { echo 'BLOCKED_BASE_BRANCH' >&2; exit 2; }
[[ "$(git -C "$repo" branch --show-current)" == "$head" ]] || { echo 'BLOCKED_HEAD_BRANCH' >&2; exit 2; }
[[ -z "$(git -C "$repo" status --porcelain=v1)" ]] || { echo 'BLOCKED_WORKTREE' >&2; exit 2; }
[[ -f "$body_file" ]] || { echo 'BLOCKED_BODY_FILE' >&2; exit 2; }
remote_url="$(git -C "$repo" remote get-url origin)"
[[ "$remote_url" == "$(jq -r .allowedRemoteUrl "$criteria")" ]] || { echo 'BLOCKED_REMOTE' >&2; exit 2; }
commit="$(git -C "$repo" rev-parse HEAD)"; body_sha="$(sha256sum "$body_file" | awk '{print $1}')"; mkdir -p "$run_dir"
jq -n --arg repo "$repo" --arg head "$head" --arg base "$base" --arg title "$title" --arg bodyFile "$body_file" --arg bodySha "$body_sha" --arg commit "$commit" --arg remoteUrl "$remote_url" --arg runDir "$run_dir" '{status:"PREFLIGHT_PASS",adapter:"pull-request",repository:$repo,remoteUrl:$remoteUrl,headBranch:$head,baseBranch:$base,commit:$commit,title:$title,bodyFile:$bodyFile,bodySha256:$bodySha,merge:false,runDir:$runDir,allowedEffects:["create one unmerged pull request"],forbiddenEffects:["merge","deploy","delete","credential-change"]}' | tee "$run_dir/preflight.json"
