#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d /tmp/openclaw-approved-e2e.XXXXXX)"
trap 'rm -rf "$tmp"' EXIT
run_dir="$(realpath "$tmp/run")"
mkdir -p "$run_dir" "$tmp/caps"
flow_id='flow-approved-e2e-123456'
approval_id='approval-approved-e2e'
jq -n \
  --arg workspace "$tmp" \
  --arg capability "$tmp/caps" \
  --arg broker "$tmp/broker.sock" \
  '{approver:"discord:334304017289314307",workspaceRoot:$workspace,capabilityRoot:$capability,brokerSocket:$broker,allowedRemoteHosts:["github.com"]}' \
  > "$tmp/runtime.json"
export OPENCLAW_RUNTIME_CONFIG="$tmp/runtime.json"
jq -n '{requiredApprover:"discord:334304017289314307"}' > "$tmp/criteria.json"
printf '%s\n' 'workflow-fixture' > "$tmp/workflow.lobster"
criteria_hash="$(sha256sum "$tmp/criteria.json" | awk '{print $1}')"
workflow_hash="$(sha256sum "$tmp/workflow.lobster" | awk '{print $1}')"
evidence_hash="$(printf '%s' evidence-fixture | sha256sum | awk '{print $1}')"
jq -n --arg runDir "$run_dir" --arg flowId "$flow_id" --arg criteriaHash "$criteria_hash" --arg workflowHash "$workflow_hash" '{status:"PREFLIGHT_PASS",adapter:"git-commit",runDir:$runDir,flowId:$flowId,revision:1,criteriaSha256:$criteriaHash,workflowSha256:$workflowHash}' > "$run_dir/preflight.json"
target_hash="$(bash "$root/verification/target-hash.sh" "$run_dir/preflight.json")"
payload="$(jq -nc --arg flowId "$flow_id" --arg approvalId "$approval_id" '{source:"gateway_verified",subject:"discord:334304017289314307",flowId:$flowId,approvalId:$approvalId}')"
payload_hash="$(printf '%s' "$payload" | sha256sum | awk '{print $1}')"
jq -n --arg flowId "$flow_id" --arg approvalId "$approval_id" --arg payload "$payload" --arg payloadHash "$payload_hash" '{schemaVersion:1,status:"IDENTITY_PASS",source:"gateway_verified",subject:"discord:334304017289314307",approvalId:$approvalId,flowId:$flowId,assertionPayload:$payload,assertionSha256:$payloadHash}' > "$run_dir/identity.json"
jq -n --arg runDir "$run_dir" --arg flowId "$flow_id" --arg approvalId "$approval_id" --arg targetHash "$target_hash" --arg criteriaHash "$criteria_hash" --arg workflowHash "$workflow_hash" --arg evidenceHash "$evidence_hash" '{operation:"git-commit",runDir:$runDir,flowId:$flowId,revision:1,approvalId:$approvalId,approver:"discord:334304017289314307",targetHash:$targetHash,criteriaHash:$criteriaHash,workflowHash:$workflowHash,evidenceHash:$evidenceHash}' > "$tmp/request.json"
jq -n '{decision:"allow-once",resolvedBy:"discord:334304017289314307"}' > "$tmp/decision.json"

capability="$tmp/caps/capability.json"
OPENCLAW_APPROVAL_CAPABILITY_ROOT="$tmp/caps" bash "$root/verification/gateway-approval-capability-bridge.sh" "$tmp/decision.json" "$tmp/request.json" "$capability" >/dev/null
export OPENCLAW_TEST_MODE=1 OPENCLAW_APPROVAL_CAPABILITY_ROOT="$tmp/caps" OPENCLAW_APPROVAL_GATE=GATEWAY_VERIFIED OPENCLAW_APPROVAL_FLOW_ID="$flow_id" OPENCLAW_APPROVAL_CAPABILITY_FILE="$capability" OPENCLAW_APPROVAL_WORKFLOW_FILE="$tmp/workflow.lobster"
cp "$run_dir/preflight.json" "$run_dir/preflight.original.json"
jq '.status="PREFLIGHT_TAMPERED"' "$run_dir/preflight.json" > "$run_dir/preflight.tampered.json"
mv "$run_dir/preflight.tampered.json" "$run_dir/preflight.json"
if bash "$root/verification/mutation-gate.sh" "$run_dir" "$tmp/criteria.json" git-commit >/dev/null 2>&1; then
  printf '%s\n' 'APPROVED_MUTATION_E2E_FAIL: target hash mismatch passed' >&2
  exit 1
fi
mv "$run_dir/preflight.original.json" "$run_dir/preflight.json"
bash "$root/verification/mutation-gate.sh" "$run_dir" "$tmp/criteria.json" git-commit >/dev/null
bash "$root/verification/approval-broker.sh" consume "$capability" git-commit "$run_dir" >/dev/null
printf '%s\n' e2e-approved > "$run_dir/mutation.marker"
[[ -s "$run_dir/mutation.marker" ]] || exit 1
if bash "$root/verification/approval-broker.sh" verify "$capability" git-commit "$run_dir" >/dev/null 2>&1; then
  printf '%s\n' 'APPROVED_MUTATION_E2E_FAIL: consumed capability was reusable' >&2
  exit 1
fi
printf '%s\n' 'APPROVED_MUTATION_E2E_PASS'
