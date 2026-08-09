# Approval delivery gap

## Finding

M3 v9 reached Task Flow state `waiting/await_lobster_approval` with approval ID
`0f323f0c`, but Gateway/Discord logs contain no corresponding native Discord
approval delivery event. Lobster returns `requiresApproval` to its tool caller;
the current Task Flow bridge persists `waitJson` but does not forward that
request to the Discord approval handler.

The restricted `approvals.plugin` forwarding block is now configured for the
`main` agent and the exact target `user:334304017289314307`. The Discord channel
is configured and allowlisted. Config validation, Gateway restart/health, and
plugin doctor passed.

## Consequence

The identity bridge cannot be positively tested merely by creating a Lobster
approval. There must first be a delivery adapter that:

1. binds approval ID, flow ID, packet hashes, and required approver;
2. sends a native Discord approval request through the existing approval route;
3. receives the authenticated Discord interaction;
4. resumes the managed flow with the trusted sender context; and
5. records `identity.json` and the delivery event in the audit log.

No external Discord message was sent automatically during this investigation.
The existing v9 wait is not retroactively converted into a plugin approval.

## Current installed bridge

The current installed Lobster bundle now contains a native bridge that calls
`plugin.approval.request`, waits with `plugin.approval.waitDecision`, binds the
authenticated `decision.resolvedBy` to `approvalIdentity`, and preserves the
Discord-origin target. `verification/check-approval-bridge.sh` and the
installed-hardening regression confirm those markers without sending a message.

This proves the static bridge contract only. A real Discord-origin positive
cycle is still required to prove delivery, authenticated interaction, managed
flow resume, and post-mutation evidence. Until that cycle is explicitly
approved and passes, no mutation is permitted.

## v10 adapter test

The first native adapter invocation failed closed with Gateway error
`missing scope: operator.approvals`. The managed flow
`14b111d7-3afe-4c3e-ad3d-adb3d8bd6888` stopped at `run_lobster`, before any
approval delivery or mutation. This proves the adapter is not yet production
ready: the plugin runtime needs a narrowly scoped, host-granted approvals RPC
capability, not a broad operator bypass.
