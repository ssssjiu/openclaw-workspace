#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
request="$tmp/request.json"
allow="$tmp/allow.json"
deny="$tmp/deny.json"
wrong="$tmp/wrong.json"
mkdir -p "$tmp/caps"
cap="$tmp/caps/capability.json"
target_hash="$(printf '%s' target | sha256sum | awk '{print $1}')"
jq -n --arg targetHash "$target_hash" '{operation:"git-commit",runDir:"/tmp/run",flowId:"flow-bridge-123456",revision:2,approvalId:"approval-bridge",approver:"discord:334304017289314307",targetHash:$targetHash,criteriaHash:("b"*64),workflowHash:("c"*64),evidenceHash:("d"*64)}' > "$request"
jq -n '{decision:"allow-once",resolvedBy:"Chat approval (discord:334304017289314307)"}' > "$allow"
jq -n '{decision:"deny",resolvedBy:"discord:334304017289314307"}' > "$deny"
jq -n '{decision:"allow-once",resolvedBy:"discord:999999999999999999"}' > "$wrong"
OPENCLAW_APPROVAL_CAPABILITY_ROOT="$tmp/caps" bash "$root/verification/gateway-approval-capability-bridge.sh" "$allow" "$request" "$cap" >/dev/null
OPENCLAW_APPROVAL_CAPABILITY_ROOT="$tmp/caps" bash "$root/verification/approval-broker.sh" verify "$cap" git-commit /tmp/run >/dev/null
if OPENCLAW_APPROVAL_CAPABILITY_ROOT="$tmp/caps" bash "$root/verification/gateway-approval-capability-bridge.sh" "$deny" "$request" "$tmp/caps/deny-cap.json" >/dev/null 2>&1; then exit 1; fi
if OPENCLAW_APPROVAL_CAPABILITY_ROOT="$tmp/caps" bash "$root/verification/gateway-approval-capability-bridge.sh" "$wrong" "$request" "$tmp/caps/wrong-cap.json" >/dev/null 2>&1; then exit 1; fi
printf '%s\n' 'GATEWAY_APPROVAL_CAPABILITY_BRIDGE_REGRESSION_PASS'
