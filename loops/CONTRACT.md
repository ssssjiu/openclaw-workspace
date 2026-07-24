# Execution contract

```text
QUEUED -> PREFLIGHT -> EXECUTING -> VERIFYING -> DELIVERING -> SUCCEEDED
             |             |            |             |
          BLOCKED        RETRY      NEEDS_WORK       RETRY_DELIVERY
```

Each run has one objective, measurable acceptance criteria, a time/tool/action
budget, and at most three total attempts. A Worker writes a result packet and
evidence. A fresh Verifier re-runs deterministic checks and reports `PASS`,
`NEEDS_WORK`, or `BLOCKED_EVALUATION`. Only `PASS` can transition to delivery.

Stop immediately for a permission, credential, safety, or external-state error.
Persist approval waits and the latest step before yielding. A missing artifact,
missing source, or unverifiable claim is a failed check; it must never be filled
by model confidence.

Every production candidate also emits observability schema v2: run/flow/thread
identity, stage records, elapsed time, mutation count, rollback, retries,
approval identity, and final evaluator status. Adapter promotion is per adapter;
no approval, evidence, or PASS result may be reused across side-effect scopes.
