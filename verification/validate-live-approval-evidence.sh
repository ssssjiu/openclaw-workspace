#!/usr/bin/env bash
set -u -o pipefail
[[ $# -eq 1 ]] || { printf 'usage: %s <evidence.json>\n' "$0" >&2; exit 2; }
file="$1"
schema="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/contracts/live-approval-evidence.schema.json"
jq -e . "$file" >/dev/null 2>&1 || { printf 'LIVE_APPROVAL_EVIDENCE_BLOCKED: invalid JSON\n' >&2; exit 2; }
jq -e . "$schema" >/dev/null 2>&1 || { printf 'LIVE_APPROVAL_EVIDENCE_BLOCKED: validator schema invalid\n' >&2; exit 2; }
jq -e '
  type=="object" and .schemaVersion==1 and .source=="gateway_verified" and .status=="IDENTITY_PASS" and
  (.approver|test("^discord:[0-9]+$")) and (.approvalId|length)>0 and (.flowId|length)>0 and
  (.revision|type)=="number" and (.revision|floor)==.revision and
  (.createdAt|type)=="string" and (.expiresAt|type)=="string" and
  (.createdAt|test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T")) and (.expiresAt|test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T")) and
  (.scope.targetHash|test("^[a-f0-9]{64}$")) and (.scope.criteriaHash|test("^[a-f0-9]{64}$")) and
  (.scope.workflowHash|test("^[a-f0-9]{64}$")) and (.scope.evidenceHash|test("^[a-f0-9]{64}$")) and
  .deliveryEvidence.status=="PASS" and .deliveryEvidence.channel=="discord" and
  (.deliveryEvidence.messageId|length)>0 and (.deliveryEvidence.deliveredAt|type)=="string" and (.deliveryEvidence.deliveredAt|test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T"))
' "$file" >/dev/null 2>&1 || { printf 'LIVE_APPROVAL_EVIDENCE_BLOCKED: contract invalid\n' >&2; exit 2; }
now="$(date +%s)"; created="$(date -d "$(jq -r .createdAt "$file")" +%s 2>/dev/null || printf -1)"; expires="$(date -d "$(jq -r .expiresAt "$file")" +%s 2>/dev/null || printf -1)"
(( expires > created && now >= created && now < expires && expires-created <= 120 )) || { printf 'LIVE_APPROVAL_EVIDENCE_BLOCKED: expired, future, or overlong approval\n' >&2; exit 2; }
printf 'LIVE_APPROVAL_EVIDENCE_PASS\n'
