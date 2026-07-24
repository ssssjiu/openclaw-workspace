# Approval identity runtime gap

## Evidence

The installed Lobster tool declares resume parameters for `action`, `approvalId`,
`approve`, `flowId`, and `flowExpectedRevision`, but no `approvedBy`, `env`, or
equivalent authenticated-principal field. Its managed resume path forwards the
fixed `runnerParams` object to the embedded runner. The workflow runtime then
reads `LOBSTER_APPROVAL_APPROVED_BY` from its own environment and fails closed
when a required approver is configured.

The OpenClaw approval manager separately records a `resolvedBy` value from the
authenticated client connection. That value is used for native exec/plugin
approval events, but the current Lobster resume envelope does not carry it into
the Lobster runtime. The two approval paths therefore cannot be treated as one
auditable approval transaction yet.

## Security decision

Do not solve this by hard-coding `LOBSTER_APPROVAL_APPROVED_BY` or accepting an
operator-supplied tool argument. Either would allow an untrusted caller to claim
the required Discord identity and would violate the approval evidence contract.

## Required upstream bridge

The Discord approval handler or Gateway resume API must create an authenticated
resume context containing:

1. the verified channel/account subject;
2. the approval ID and managed flow ID;
3. the exact workflow packet hash or approval request binding;
4. a runtime-only identity assertion that is not model-controlled; and
5. `LOBSTER_APPROVAL_APPROVED_BY` (or an equivalent first-class parameter) set
   from that verified subject before Lobster executes the resume.

The bridge must emit `identity.json` with `source: gateway_verified` and a
hash-bound assertion payload. Until that exists, promotion remains BLOCKED and
the target must remain unchanged.

## Applied local bridge

The installed Lobster plugin now copies the Gateway-trusted
`requesterSenderId` into `LOBSTER_APPROVAL_APPROVED_BY` only for a resume tool
call. For Discord contexts it normalizes the value to `discord:<snowflake>`.
The value is not exposed as a model-facing parameter. Plugin syntax, plugin
doctor, Gateway health, and restart checks passed.

This is a local installed-package patch and may be replaced by a future OpenClaw
upgrade. It must be upstreamed or re-applied through the plugin build process
before production use.

## Current result

The v8 managed flow demonstrated the intended fail-closed behavior: identity was
not supplied, the flow failed before canary/apply, and `target.txt` remained
`L3_BASELINE`. A real Discord-originated approval cycle is still required to
prove the positive path.
