#!/usr/bin/env bash
set -u -o pipefail
[[ "${OPENCLAW_ENABLE_EXTERNAL_DELIVERY:-0}" == 1 && $# -eq 1 ]] || { printf '%s\n' 'BLOCKED_EXTERNAL_DELIVERY' >&2; exit 2; }
run_dir="$(realpath "$1")"
url="$(jq -r .url "$run_dir/create.json")"
[[ -n "$url" && "$url" != "null" ]] || { printf '%s\n' 'BLOCKED_SCOPE: PR url missing' >&2; exit 2; }
gh pr close "$url" --comment "Automated approval-adapter test cycle: closing without merge to keep the fixture branch reusable." >/dev/null || { printf '%s\n' 'ROLLBACK_FAILED: could not close pull request' >&2; exit 1; }
data="$(gh pr view "$url" --json state,mergedAt 2>/dev/null)" || { printf '%s\n' 'ROLLBACK_FAILED: could not verify closed state' >&2; exit 1; }
jq -e '.state=="CLOSED" and (.mergedAt == null)' <<<"$data" >/dev/null || { printf '%s\n' 'ROLLBACK_FAILED: pull request not confirmed closed and unmerged' >&2; exit 1; }
jq -n --arg url "$url" '{status:"ROLLBACK_PASS",url:$url,merged:false,summary:"Pull request closed without merge; fixture branch remains reusable for future test cycles."}' | tee "$run_dir/rollback.json"
