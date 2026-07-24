#!/usr/bin/env bash
set -u -o pipefail

workspace_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
workflow="$workspace_root/loops/repository-health-check/health-check-l2.lobster"
criteria="$workspace_root/loops/repository-health-check/criteria.json"
input="$(cat)"
report="$(printf '%s\n' "$input" | sed -n 's/^report=//p' | tail -1)"

if [[ -z "$report" || ! -f "$report" ]]; then
  printf '%s\n' 'approval manifest could not resolve report path' >&2
  exit 2
fi

jq -n \
  --arg report "$report" \
  --arg reportSha256 "$(sha256sum "$report" | awk '{print $1}')" \
  --arg workflowSha256 "$(sha256sum "$workflow" | awk '{print $1}')" \
  --arg criteriaSha256 "$(sha256sum "$criteria" | awk '{print $1}')" \
  --arg generatedAt "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  '{schemaVersion:1, scope:"report-verification-only", report:$report, reportSha256:$reportSha256, workflowSha256:$workflowSha256, criteriaSha256:$criteriaSha256, generatedAt:$generatedAt, sideEffects:[]}'
