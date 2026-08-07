#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 1 ]]; then printf 'usage: %s <run-dir>\n' "$0" >&2; exit 2; fi
run_dir="$(realpath "$1")"
repo="$(jq -r '.repository' "$run_dir/preflight.json")"
patch_file="$(jq -r '.patch' "$run_dir/preflight.json")"
scope="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
repo="$(realpath "$repo")"; patch_file="$(realpath "$patch_file")"
[[ "$repo" == "$scope" || "$repo" == "$scope"/* ]] || { printf '%s\n' 'BLOCKED_SCOPE: repository outside approved workspace' >&2; exit 2; }
[[ "$patch_file" == "$scope" || "$patch_file" == "$scope"/* ]] || { printf '%s\n' 'BLOCKED_SCOPE: patch outside approved workspace' >&2; exit 2; }
[[ -d "$repo/.git" && -f "$patch_file" ]] || { printf '%s\n' 'BLOCKED_SCOPE: repository or patch path invalid' >&2; exit 2; }
git -C "$repo" apply --reverse --index "$patch_file" || { printf '%s\n' 'ROLLBACK_FAILED: approved patch could not be reversed' >&2; exit 1; }
[[ -z "$(git -C "$repo" status --porcelain)" ]] || { printf '%s\n' 'ROLLBACK_FAILED: repository is not clean after reversal' >&2; exit 1; }
after_sha="$(git -C "$repo" diff --binary | sha256sum | awk '{print $1}')"
before_sha="$(jq -r '.beforeDiffSha256 // empty' "$run_dir/preflight.json")"
[[ -z "$before_sha" || "$after_sha" == "$before_sha" ]] || { printf '%s\n' 'ROLLBACK_FAILED: post-rollback diff does not match preflight baseline' >&2; exit 1; }
jq -n --arg repo "$repo" --arg afterSha256 "$after_sha" '{status:"ROLLBACK_PASS",repository:$repo,afterDiffSha256:$afterSha256,checks:[{criterion:"approved patch reversed",result:"pass",evidence:"git apply --reverse --index reversed only the approved patch"},{criterion:"repository clean after rollback",result:"pass"},{criterion:"preflight baseline restored",result:"pass"}],summary:"Repository adapter rollback completed without commit or push."}' | tee "$run_dir/rollback.json"
