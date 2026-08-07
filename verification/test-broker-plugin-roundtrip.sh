#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d /tmp/openclaw-broker-plugin.XXXXXX)"
trap 'kill "${daemon:-0}" 2>/dev/null || true; rm -rf "$tmp"' EXIT
socket="$tmp/broker.sock"
caps="$tmp/caps"
mkdir -p "$caps"
python3 "$root/verification/approval-broker-daemon.py" --socket "$socket" --capability-root "$caps" --broker-script "$root/verification/approval-broker.sh" >/dev/null 2>&1 &
daemon=$!
for _ in 1 2 3 4 5 6 7 8 9 10; do [[ -S "$socket" ]] && break; sleep 0.05; done
[[ -S "$socket" ]] || { printf '%s\n' 'BROKER_PLUGIN_ROUNDTRIP_BLOCKED: socket did not start' >&2; exit 2; }
approver="$(jq -r .approver "$root/config/runtime.json")"
(cd "$root" && CAPROOT="$caps" APPROVER="$approver" node --input-type=module - "$socket" <<'NODE'
import assert from "node:assert/strict";
import { consumePluginApprovalCapability, issuePluginApprovalCapability } from "./distribution/plugin-adapter/approval-capability-bridge.mjs";
const socketPath = process.argv[2];
const capability = await issuePluginApprovalCapability({
  socketPath,
  capabilityFile: "roundtrip.json",
  operation: "git-commit",
  runDir: "/tmp/openclaw-broker-plugin-run",
  flowId: "flow-broker-plugin-1234567890123456",
  revision: 1,
  approvalId: "approval-broker-plugin-1234567890123456",
  targetHash: "a".repeat(64),
  criteriaHash: "b".repeat(64),
  workflowHash: "c".repeat(64),
  evidenceHash: "d".repeat(64),
  resolvedBy: process.env.APPROVER,
});
assert.equal(capability.capabilityFile, `${process.env.CAPROOT}/roundtrip.json`);
assert.equal(capability.capability.status, "APPROVED");
const consumed = await consumePluginApprovalCapability({
  socketPath,
  capabilityFile: "roundtrip.json",
  operation: "git-commit",
  runDir: "/tmp/openclaw-broker-plugin-run",
});
assert.equal(consumed.ok, true);
console.log("BROKER_PLUGIN_ROUNDTRIP_PASS");
NODE
)
