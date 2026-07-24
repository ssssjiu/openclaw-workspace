#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 3 ]]; then printf 'usage: %s <repo> <patch-file> <run-dir>\n' "$0" >&2; exit 2; fi
workspace_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
"$workspace_root/verification/require-agent-graph.sh" "${OPENCLAW_GRAPH_ID:-}" "${OPENCLAW_EVALUATOR_SESSION_KEY:-}" >/dev/null || exit 2
repo="$(realpath "$1")"
patch_file="$(realpath "$2")"
run_dir="$(realpath -m "$3")"
scope_root="/home/ssssjiu/.openclaw/workspace"
adapter_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
implementation_hash="$(bash "$adapter_dir/implementation-hash.sh")" || { printf '%s\n' 'BLOCKED_IMPLEMENTATION: adapter manifest could not be calculated' >&2; exit 2; }
[[ "$repo" == "$scope_root" || "$repo" == "$scope_root"/* ]] || { printf '%s\n' 'BLOCKED_SCOPE: repository outside approved workspace' >&2; exit 2; }
[[ -d "$repo/.git" ]] || { printf '%s\n' 'BLOCKED_REPOSITORY: not a Git worktree' >&2; exit 2; }
[[ -f "$patch_file" ]] || { printf '%s\n' 'BLOCKED_PATCH: patch file missing' >&2; exit 2; }
[[ -z "$(git -C "$repo" status --porcelain)" ]] || { printf '%s\n' 'BLOCKED_WORKTREE: repository must have no staged, unstaged, or untracked changes' >&2; exit 2; }
mkdir -p "$run_dir"
patch_sha="$(sha256sum "$patch_file" | awk '{print $1}')"
before_sha="$(git -C "$repo" diff --binary | sha256sum | awk '{print $1}')"
git -C "$repo" apply --check "$patch_file" || { printf '%s\n' 'BLOCKED_PATCH: git apply --check failed' >&2; exit 2; }
mapfile -t changed_files < <(awk '/^\+\+\+ b\// {sub(/^\+\+\+ b\//, ""); print}' "$patch_file" | sort -u)
(( ${#changed_files[@]} > 0 )) || { printf '%s\n' 'BLOCKED_PATCH: patch names no files' >&2; exit 2; }
for file in "${changed_files[@]}"; do
  [[ "$file" != /* && "$file" != ../* && "$file" != */../* && "$file" != .. ]] || { printf 'BLOCKED_SCOPE: patch names unsafe path: %s\n' "$file" >&2; exit 2; }
  git -C "$repo" ls-files --error-unmatch -- "$file" >/dev/null 2>&1 || { printf 'BLOCKED_FILE: patch targets non-tracked file: %s\n' "$file" >&2; exit 2; }
done
printf '%s\n' "${changed_files[@]}" | jq -Rsc 'split("\n") | map(select(length > 0))' > "$run_dir/changed-files.json"
jq -n --arg adapter repository-file-change --arg repo "$repo" --arg patch "$patch_file" --arg patchSha256 "$patch_sha" --arg beforeSha256 "$before_sha" --arg implementationHash "$implementation_hash" --slurpfile changedFiles "$run_dir/changed-files.json" '{status:"PREFLIGHT_PASS",adapter:$adapter,repository:$repo,patch:$patch,patchSha256:$patchSha256,beforeDiffSha256:$beforeSha256,implementationManifestSha256:$implementationHash,changedFiles:$changedFiles[0],sideEffects:["modify only files named by the approved patch"],forbiddenEffects:["push","pull-request","deploy","delete","restart","credential-change"]}' | tee "$run_dir/preflight.json"
