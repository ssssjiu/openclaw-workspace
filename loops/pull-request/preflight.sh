#!/usr/bin/env bash
set -u -o pipefail
[[ $# -eq 5 ]] || exit 2
repo="$(realpath "$1")"; base="$2"; head="$3"; title="$4"; run_dir="$(realpath -m "$5")"; root="$(cd "$(dirname "$0")/../.." && pwd)"
[[ "$repo" == "$root" || "$repo" == "$root"/* ]] || { printf '%s\n' 'BLOCKED_SCOPE' >&2; exit 2; }
[[ -d "$repo/.git" && -n "$base" && -n "$head" && -n "$title" ]] || exit 2
remote_url="$(git -C "$repo" remote get-url origin 2>/dev/null || true)"; [[ "$remote_url" =~ ^https://github\.com/[^/]+/[^/]+\.git$ ]] || { printf '%s\n' 'BLOCKED_REMOTE' >&2; exit 2; }
commit="$(git -C "$repo" rev-parse "$head^{commit}" 2>/dev/null || true)"; [[ "$commit" =~ ^[0-9a-f]{40}$ ]] || { printf '%s\n' 'BLOCKED_COMMIT' >&2; exit 2; }
mkdir -p "$run_dir"; jq -n --arg repo "$repo" --arg remote "$remote_url" --arg base "$base" --arg head "$head" --arg title "$title" --arg commit "$commit" '{status:"PREFLIGHT_PASS",adapter:"pull-request",repository:$repo,remoteUrl:$remote,base:$base,head:$head,title:$title,commit:$commit,merge:false,deploy:false}' | tee "$run_dir/preflight.json"
