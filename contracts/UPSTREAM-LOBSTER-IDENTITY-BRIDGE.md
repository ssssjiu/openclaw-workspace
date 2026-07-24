# Upstream Lobster identity bridge

The local runtime patch is intentionally recorded here so an OpenClaw upgrade
does not silently remove the security behavior.

## Required code changes

In the Lobster plugin tool factory:

1. Read `requesterSenderId` and `messageChannel` from the trusted
   `OpenClawPluginToolContext`.
2. Normalize a Discord sender to `discord:<snowflake>`.
3. Never add an `approvedBy` field to the model-facing tool schema.
4. For `action === "resume"` only, pass the trusted identity to the embedded
   runner through a runtime-only field.

In the embedded runner context:

1. Copy the runtime-only identity into `LOBSTER_APPROVAL_APPROVED_BY` only for
   resume execution.
2. Do not overwrite the process environment for normal runs.
3. Do not accept identity from pipeline args, `argsJson`, or model tool args.

## Acceptance tests

- Direct Gateway `/tools/invoke` without a trusted sender remains
  `BLOCKED_IDENTITY`.
- A real Discord-originated resume supplies `discord:<snowflake>` and passes
  the exact `required_approver` check.
- A non-Discord or mismatched sender is rejected.
- Identity is persisted into `identity.json` with
  `source: gateway_verified` and a flow-bound assertion hash.
- Gateway restart and plugin reload preserve the behavior.
- OpenClaw upgrade smoke test detects whether the bridge disappeared.
- The adapter's in-process Gateway request has an explicit
  `operator.approvals` capability or an equivalent host API; it must not rely
  on broad operator scopes.

## Current local implementation

The installed package currently contains this behavior in the Lobster plugin
bundle under the OpenClaw npm project. It is a local patch, not yet an upstream
OpenClaw release, and production promotion remains blocked until the real
Discord positive path is demonstrated.
