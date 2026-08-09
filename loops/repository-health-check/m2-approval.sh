#!/usr/bin/env bash
set -u -o pipefail

# M2 keeps the approval boundary explicit. This command is only reached after
# the Lobster approval step and verifies that the exact approved artifacts are
# still unchanged. It does not publish, send, restart, install, commit, or deploy.
workspace_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
manifest="$(cat)"
report="$(printf '%s' "$manifest" | jq -r '.report // empty')"

if [[ -z "$report" || ! -f "$report" ]]; then
  printf '%s\n' 'approved report is missing' >&2
  exit 2
fi

expected_report_sha="$(printf '%s' "$manifest" | jq -r '.reportSha256 // empty')"
expected_workflow_sha="$(printf '%s' "$manifest" | jq -r '.workflowSha256 // empty')"
expected_criteria_sha="$(printf '%s' "$manifest" | jq -r '.criteriaSha256 // empty')"
actual_report_sha="$(sha256sum "$report" | awk '{print $1}')"
actual_workflow_sha="$(sha256sum "$workspace_root/loops/repository-health-check/health-check-m2.lobster" | awk '{print $1}')"
actual_criteria_sha="$(sha256sum "$workspace_root/loops/repository-health-check/criteria.json" | awk '{print $1}')"

[[ "$expected_report_sha" == "$actual_report_sha" ]] || { printf '%s\n' 'approved report hash changed' >&2; exit 2; }
[[ "$expected_workflow_sha" == "$actual_workflow_sha" ]] || { printf '%s\n' 'approved workflow hash changed' >&2; exit 2; }
[[ "$expected_criteria_sha" == "$actual_criteria_sha" ]] || { printf '%s\n' 'approved criteria hash changed' >&2; exit 2; }
grep -q -- '- Status: PASS' "$report" || { printf '%s\n' 'approved report is not PASS' >&2; exit 1; }
jq -n --arg report "$report" --arg reportSha256 "$actual_report_sha" '{status:"PASS", scope:"report-verification-only", report:$report, reportSha256:$reportSha256, sideEffects:[]}'
