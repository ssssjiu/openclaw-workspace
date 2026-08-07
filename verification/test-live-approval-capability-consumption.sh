#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d /tmp/openclaw-live-approval-consume.XXXXXX)"
broker_pid=""
trap 'kill "${broker_pid:-}" 2>/dev/null || true; rm -rf -- "$tmp"' EXIT
run_dir="$tmp/run"
mkdir -p "$run_dir" "$tmp/caps" "$tmp/evidence"
flow_id='live-approval-consume-test'
approval_id='plugin:live-approval-consume-test'
approver='discord:123456789'
target="$tmp/target.txt"
printf '%s\n' BASELINE > "$target"
printf '%s\n' 'workflow-fixture' > "$tmp/workflow.lobster"
jq -n --arg approver "$approver" --arg workspace "$root" --arg capabilityRoot "$tmp/caps" --arg brokerSocket "$tmp/broker.sock" \
  '{approver:$approver,workspaceRoot:$workspace,capabilityRoot:$capabilityRoot,brokerSocket:$brokerSocket,allowedRemoteHosts:["github.com"]}' > "$tmp/runtime.json"
export OPENCLAW_RUNTIME_CONFIG="$tmp/runtime.json"
export OPENCLAW_APPROVAL_CAPABILITY_ROOT="$tmp/caps"
export OPENCLAW_APPROVAL_CAPABILITY_FILE="$tmp/caps/live.json"
export OPENCLAW_APPROVAL_GATE=GATEWAY_VERIFIED
export OPENCLAW_APPROVAL_FLOW_ID="$flow_id"
export OPENCLAW_APPROVAL_WORKFLOW_FILE="$tmp/workflow.lobster"
export OPENCLAW_BROKER_SOCKET="$tmp/broker.sock"
python3 "$root/verification/approval-broker-daemon.py" --socket "$OPENCLAW_BROKER_SOCKET" --capability-root "$tmp/caps" --broker-script "$root/verification/approval-broker.sh" >/dev/null 2>&1 &
broker_pid=$!
for _ in {1..40}; do [[ -S "$OPENCLAW_BROKER_SOCKET" ]] && break; sleep 0.05; done
[[ -S "$OPENCLAW_BROKER_SOCKET" ]] || { printf "LIVE_APPROVAL_CONSUME_TEST_FAIL: broker socket unavailable\n" >&2; exit 2; }
jq -n --arg approver "$approver" '{requiredApprover:$approver}' > "$tmp/criteria.json"
criteria_hash="$(sha256sum "$tmp/criteria.json" | awk '{print $1}')"
workflow_hash="$(sha256sum "$tmp/workflow.lobster" | awk '{print $1}')"
evidence_hash="$(printf '%s' evidence | sha256sum | awk '{print $1}')"
jq -n --arg runDir "$run_dir" --arg flowId "$flow_id" --arg criteriaHash "$criteria_hash" --arg workflowHash "$workflow_hash" \
  '{status:"PREFLIGHT_PASS",adapter:"workflow-run",runDir:$runDir,flowId:$flowId,revision:1,criteriaSha256:$criteriaHash,workflowSha256:$workflowHash}' > "$run_dir/preflight.json"
target_hash="$(bash "$root/verification/target-hash.sh" "$run_dir/preflight.json")"
payload="$(jq -nc --arg flowId "$flow_id" --arg approvalId "$approval_id" --arg subject "$approver" '{source:"gateway_verified",subject:$subject,flowId:$flowId,approvalId:$approvalId}')"
payload_hash="$(printf '%s' "$payload" | sha256sum | awk '{print $1}')"
jq -n --arg flowId "$flow_id" --arg approvalId "$approval_id" --arg payload "$payload" --arg payloadHash "$payload_hash" --arg approver "$approver" \
  '{schemaVersion:1,status:"IDENTITY_PASS",source:"gateway_verified",subject:$approver,approvalId:$approvalId,flowId:$flowId,assertionPayload:$payload,assertionSha256:$payloadHash}' > "$run_dir/identity.json"
jq -n --arg operation workflow-run --arg runDir "$run_dir" --arg flowId "$flow_id" --arg approvalId "$approval_id" --arg approver "$approver" --arg targetHash "$target_hash" --arg criteriaHash "$criteria_hash" --arg workflowHash "$workflow_hash" --arg evidenceHash "$evidence_hash" \
  '{operation:$operation,runDir:$runDir,flowId:$flowId,revision:1,approvalId:$approvalId,approver:$approver,targetHash:$targetHash,criteriaHash:$criteriaHash,workflowHash:$workflowHash,evidenceHash:$evidenceHash}' > "$tmp/request.json"
jq -n --arg approver "$approver" '{decision:"allow-once",resolvedBy:$approver}' > "$tmp/decision.json"
jq -n --arg approvalId "$approval_id" '{schemaVersion:1,status:"PASS",approvalId:$approvalId,approvalKind:"plugin",channel:"discord",target:"user:123456789",accountId:"default",messageIds:["test-message"],deliveredAt:"2026-07-28T00:00:00Z"}' > "$tmp/evidence/delivery.json"
export OPENCLAW_APPROVAL_EVIDENCE_DIR="$tmp/evidence"
bash "$root/verification/gateway-approval-capability-bridge.sh" "$tmp/decision.json" "$tmp/request.json" "$OPENCLAW_APPROVAL_CAPABILITY_FILE" >/dev/null
bash "$root/verification/live-approval-apply.sh" <<<"$(jq -n --arg runDir "$run_dir" --arg criteria "$tmp/criteria.json" --arg target "$target" '{runDir:$runDir,criteria:$criteria,target:$target}')" >/dev/null
[[ "$(cat "$target")" == LIVE_APPLIED ]] || { printf '%s\n' 'LIVE_APPROVAL_CONSUME_TEST_FAIL: mutation did not apply' >&2; exit 1; }
if bash "$root/verification/approval-broker.sh" verify "$OPENCLAW_APPROVAL_CAPABILITY_FILE" workflow-run "$run_dir" >/dev/null 2>&1; then
  printf '%s\n' 'LIVE_APPROVAL_CONSUME_TEST_FAIL: capability remained reusable' >&2
  exit 1
fi
[[ -n "$(find "$tmp/caps/consumed" -type f -print -quit 2>/dev/null)" ]] || { printf '%s\n' 'LIVE_APPROVAL_CONSUME_TEST_FAIL: consumed record missing' >&2; exit 1; }
printf '%s\n' 'LIVE_APPROVAL_CAPABILITY_CONSUMPTION_PASS'
