#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d /tmp/openclaw-live-approval.XXXXXX)"
trap 'gio trash "$tmp" >/dev/null 2>&1 || rm -rf -- "$tmp"' EXIT
now="$(date -u +%Y-%m-%dT%H:%M:%SZ)"; expires="$(date -u -d '+90 seconds' +%Y-%m-%dT%H:%M:%SZ)"
jq -n --arg now "$now" --arg expires "$expires" '{schemaVersion:1,status:"IDENTITY_PASS",source:"gateway_verified",approver:"discord:123456789",approvalId:"approval-fixture",flowId:"flow-fixture",revision:3,createdAt:$now,expiresAt:$expires,scope:{targetHash:("a"*64),criteriaHash:("b"*64),workflowHash:("c"*64),evidenceHash:("d"*64)},deliveryEvidence:{status:"PASS",channel:"discord",messageId:"message-fixture",deliveredAt:$now}}' > "$tmp/valid.json"
bash "$root/verification/validate-live-approval-evidence.sh" "$tmp/valid.json" >/dev/null || { printf 'LIVE_APPROVAL_TEST_BLOCKED: valid evidence rejected\n' >&2; exit 2; }
jq '.expiresAt="2020-01-01T00:00:00Z"' "$tmp/valid.json" > "$tmp/stale.json"
if bash "$root/verification/validate-live-approval-evidence.sh" "$tmp/stale.json" >/dev/null 2>&1; then printf 'LIVE_APPROVAL_TEST_BLOCKED: stale evidence accepted\n' >&2; exit 2; fi
printf 'LIVE_APPROVAL_EVIDENCE_TEST_PASS\n'
