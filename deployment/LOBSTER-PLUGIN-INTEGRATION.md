# Lobster plugin integration contract

The installed `@openclaw/lobster@2026.7.1` currently performs Discord approval
and returns `resolvedBy`, but it does not call the broker socket. The durable
source change must be made in the pinned plugin source/build.

After `plugin.approval.waitDecision` returns `allow-once`, the plugin must:

1. Normalize and verify `resolvedBy` against runtime config.
2. Build a request containing operation, flowId, runDir, approvalId, approver,
   and targetHash.
3. Call `issueApprovalCapability()` from
   `distribution/plugin-adapter/approval-capability-client.mjs`.
4. Pass only the returned capability basename and runtime-managed socket context
   to the authorized mutation child.
5. Call `consumeApprovalCapability()` before the side effect.

The plugin must never accept the capability path, issuer flag, approver, or gate
status from workflow text or model output. Missing broker response is a failure,
not a deferred success.

The public package contains the adapter and contract; it does not patch the
installed npm `dist/index.js` because that would be lost on upgrade.
