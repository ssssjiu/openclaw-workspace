# Operation Readiness Contract

This contract is the fail-closed gate for any mutation, external delivery,
restart, installation, commit, push, deployment, message, or deletion.

## Required gates

1. `openclaw config validate` passes.
2. Gateway health is confirmed when the operation requires Gateway state. A
   successful `gateway status --require-rpc` is an accepted stronger RPC probe
   when the dedicated health method is unavailable; both probes must be
   recorded when they disagree.
3. Security audit has zero critical findings.
4. The current graph, TaskFlow revision, target, and retained final receipt
   hashes match. Detailed evidence may be ephemeral only if it was verified
   before cleanup.
5. A fresh-context Verifier returns `PASS` for every acceptance criterion.
6. The approval identity is Gateway-verified and matches the approved scope.
7. The operation has a deterministic post-check and a tested rollback path.

## Mandatory stop conditions

- Missing, stale, or mismatched approval identity
- Missing evidence for a material claim
- Worker-only completion claim
- Unknown or stale evidence
- Timeout, context overflow, permission, credential, or tool failure
- TaskFlow state/revision mismatch
- Target, workflow, criteria, or evidence hash drift
- Any security audit critical finding

## Reporting contract

Material claims must be labelled `VERIFIED`, `INFERRED`, or `UNKNOWN`.
`VERIFIED` requires reproducible evidence. `INFERRED` must state the source
claims and the inference. `UNKNOWN` is the required result when evidence is
missing or cannot be independently checked. `BLOCKED_EVALUATION` is used when
the verifier cannot safely decide.

Until the approval-delivery and evidence contracts both pass their positive and
negative tests, commit, push, deployment, external message, deletion,
credential changes, and unattended mutation remain disabled.

Detailed execution artifacts may be deleted after verification, but only a
minimal final receipt may support a later `VERIFIED` claim. If the receipt or
its referenced hashes are missing, the later claim is `UNKNOWN`.

## Current baseline interpretation

The 2026-07-25 baseline has zero security critical findings and passes the
structural/live-orchestrator checks, but has five known stale TaskFlow warnings.
Those flows are preserved as test/recovery evidence until classified; they do
not authorize production mutation.

The 2026-07-25 investigation established that the probe disagreement is
execution-context dependent: five consecutive probes outside the sandbox
passed, while five consecutive probes inside the sandbox failed. Readiness
therefore accepts a fresh JSON health artifact produced by a trusted
outside-sandbox probe through `OPENCLAW_GATEWAY_HEALTH_EVIDENCE`; the artifact
is validated before it can count as Gateway evidence. A sandbox-local failed
probe is not silently treated as a Gateway PASS.
