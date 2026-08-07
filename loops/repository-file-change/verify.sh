#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 1 ]]; then printf 'usage: %s <run-dir>\n' "$0" >&2; exit 2; fi
run_dir="$(realpath "$1")"
repo="$(jq -r '.repository' "$run_dir/preflight.json")"
scope="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
repo="$(realpath "$repo")"
[[ "$repo" == "$scope" || "$repo" == "$scope"/* ]] || { printf '%s\n' 'BLOCKED_SCOPE: repository outside approved workspace' >&2; exit 2; }
[[ -d "$repo/.git" ]] || { printf '%s\n' 'BLOCKED_SCOPE: repository path invalid' >&2; exit 2; }
git -C "$repo" diff --cached --check || { printf '%s\n' 'NEEDS_WORK: staged diff check failed' >&2; exit 1; }
changed="$(git -C "$repo" diff --cached --name-only)"
[[ -n "$changed" ]] || { printf '%s\n' 'NEEDS_WORK: no staged change detected' >&2; exit 1; }
actual_files="$(printf '%s\n' "$changed" | jq -Rsc 'split("\n") | map(select(length > 0))')"
jq -e --argjson actual "$actual_files" '.changedFiles == $actual' "$run_dir/preflight.json" >/dev/null || { printf '%s\n' 'NEEDS_WORK: staged files differ from approved allowlist' >&2; exit 1; }
after_sha="$(git -C "$repo" diff --cached --binary | sha256sum | awk '{print $1}')"
jq -n --arg repo "$repo" --argjson changedFiles "$actual_files" --arg afterSha256 "$after_sha" '{status:"VERIFY_PASS",repository:$repo,changedFiles:$changedFiles,afterDiffSha256:$afterSha256,checks:[{criterion:"staged diff has no whitespace errors",result:"pass"},{criterion:"post-change diff exists",result:"pass"},{criterion:"changed files equal approved allowlist",result:"pass"}],requiredFixes:[],summary:"Repository file-change adapter verification passed; commit and push were not performed."}' | tee "$run_dir/verification.json"
