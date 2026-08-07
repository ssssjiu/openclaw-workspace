import assert from "node:assert/strict";
import net from "node:net";
import { issuePluginApprovalCapability } from "../distribution/plugin-adapter/approval-capability-bridge.mjs";

const base = {
  socketPath: "/run/openclaw-broker/broker.sock",
  capabilityFile: "test.json",
  operation: "git-commit",
  runDir: "/opt/openclaw-workspace/loops/git-commit/runs/test",
  flowId: "flow-1234567890123456",
  revision: 1,
  approvalId: "approval-1234567890123456",
  targetHash: "a".repeat(64),
  criteriaHash: "b".repeat(64),
  workflowHash: "c".repeat(64),
  evidenceHash: "d".repeat(64),
  resolvedBy: "Chat approval (discord:123456789012345678)",
};

await assert.rejects(() => issuePluginApprovalCapability({ ...base, resolvedBy: "discord:other" }), /format is invalid/);
await assert.rejects(() => issuePluginApprovalCapability({ ...base, approver: "discord:999999999999999999" }), /identity mismatch/);
await assert.rejects(() => issuePluginApprovalCapability({ ...base, targetHash: "not-a-hash" }), /targetHash is invalid/);
await assert.rejects(() => issuePluginApprovalCapability({ ...base, capabilityFile: "/tmp/escape.json" }), /safe JSON basename/);

const socketPath = `/tmp/openclaw-plugin-bridge-${process.pid}.sock`;
const server = net.createServer((socket) => {
  let buffer = "";
  socket.setEncoding("utf8");
  socket.on("data", (chunk) => {
    buffer += chunk;
    if (!buffer.includes("\n")) return;
    const request = JSON.parse(buffer.trim());
    assert.equal(request.action, "issue");
    assert.equal(request.request.approver, "discord:123456789012345678");
    socket.end(JSON.stringify({ ok: true, capability: { status: "issued" } }) + "\n");
  });
});
await new Promise((resolve, reject) => {
  server.once("error", reject);
  server.listen(socketPath, resolve);
});
try {
  const response = await issuePluginApprovalCapability({ ...base, socketPath });
  assert.deepEqual(response, { ok: true, capability: { status: "issued" } });
} finally {
  await new Promise((resolve) => server.close(resolve));
}
console.log("PLUGIN_APPROVAL_BRIDGE_REGRESSION_PASS");
