# OpenClaw safety distribution troubleshooting

## Installer rejects the package

Run the installer from a generated public package containing PUBLIC_PACKAGE_MANIFEST.json. Do not run it from the private repository or QA artifact.

## Approver identity rejected

Use the canonical form discord:<numeric-user-id>. The value must match the Discord exec-approval target and the runtime approver field. Display names such as Discord approval (default) are not accepted as identities.

## Approval is delivered but the workflow does not resume

Check that the Gateway approval log contains a sent Discord message ID, an allow-once decision, and a matching approval ID. Missing delivery evidence is fail-closed; do not add an approvalId or capability file by hand.

## Capability already consumed or cannot move

Verify that the broker capability root and its consumed directory are writable by the broker service, that both directories are on a writable filesystem, and that the broker service has ReadWritePaths for them. Re-request approval after fixing the filesystem; one-time capabilities are never reused.

## Capability hash mismatch

Rebuild the approval request from the exact workflow file and target. Do not edit the workflow after approval. A changed workflow, target, criteria, or evidence hash requires a new approval.

## Services fail after installation

Inspect systemd status and logs for both openclaw-broker.service and openclaw-gateway.service. Confirm the rendered runtime paths, config root, broker socket, ownership, and hardening policy before starting services.

## Evidence and rollback

Keep the new run directory, delivery receipt, evidence ledger, capability-consumption record, and rollback result together. A successful command without these artifacts is not a completed E2E verification.
