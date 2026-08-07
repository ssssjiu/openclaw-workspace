#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 1 ]]; then printf 'usage: %s <run-dir>\n' "$0" >&2; exit 2; fi
run_dir="$(realpath "$1")"
adapter_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="$(jq -r '.repository' "$run_dir/preflight.json")"
patch_file="$(jq -r '.patch' "$run_dir/preflight.json")"
scope="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
repo="$(realpath "$repo")"; patch_file="$(realpath "$patch_file")"
[[ "$repo" == "$scope" || "$repo" == "$scope"/* ]] || { printf '%s\n' 'BLOCKED_SCOPE: repository outside approved workspace' >&2; exit 2; }
[[ "$patch_file" == "$scope" || "$patch_file" == "$scope"/* ]] || { printf '%s\n' 'BLOCKED_SCOPE: patch outside approved workspace' >&2; exit 2; }
[[ -d "$repo/.git" && -f "$patch_file" ]] || { printf '%s\n' 'BLOCKED_SCOPE: repository or patch path invalid' >&2; exit 2; }
patch_sha="$(sha256sum "$patch_file" | awk '{print $1}')"
implementation_hash="$(bash "$adapter_dir/implementation-hash.sh")" || { printf '%s\n' 'BLOCKED_IMPLEMENTATION: adapter manifest could not be calculated' >&2; exit 2; }
jq -e --arg sha "$patch_sha" --arg implementationHash "$implementation_hash" '.status == "PREFLIGHT_PASS" and (.beforeDiffSha256|type)=="string" and .patchSha256 == $sha and .implementationManifestSha256 == $implementationHash' "$run_dir/preflight.json" >/dev/null || { printf '%s\n' 'BLOCKED_PACKET: preflight patch or implementation binding failed' >&2; exit 2; }
before_sha="$(jq -r '.beforeDiffSha256' "$run_dir/preflight.json")"
current_before_sha="$(git -C "$repo" diff --binary | sha256sum | awk '{print $1}')"
[[ "$current_before_sha" == "$before_sha" ]] || { printf '%s\n' 'BLOCKED_TOCTOU: repository changed after preflight/canary' >&2; exit 2; }
git -C "$repo" apply --check "$patch_file" || { printf '%s\n' 'BLOCKED_PATCH: patch no longer applies cleanly' >&2; exit 2; }
git -C "$repo" apply --index "$patch_file" || { printf '%s\n' 'APPLY_FAILED: patch application failed' >&2; exit 1; }
actual_files="$(git -C "$repo" diff --cached --name-only | jq -Rsc 'split("\n") | map(select(length > 0))')"
if ! jq -e --argjson actual "$actual_files" '.changedFiles == $actual' "$run_dir/preflight.json" >/dev/null; then
  if git -C "$repo" apply --reverse --index "$patch_file" >/dev/null 2>&1; then
    printf '%s\n' 'BLOCKED_SCOPE: applied patch exceeded approved file allowlist; automatic rollback completed' >&2
  else
    printf '%s\n' 'BLOCKED_SCOPE: applied patch exceeded approved file allowlist; automatic rollback failed' >&2
  fi
  exit 2
fi
after_sha="$(git -C "$repo" diff --cached --binary | sha256sum | awk '{print $1}')"
jq -n --arg repo "$repo" --arg patch "$patch_file" --arg afterSha256 "$after_sha" --argjson changedFiles "$actual_files" '{status:"APPLY_PASS",repository:$repo,patch:$patch,changedFiles:$changedFiles,afterDiffSha256:$afterSha256,sideEffects:["approved patch applied to Git index; no commit or push"]}' | tee "$run_dir/apply.json"
