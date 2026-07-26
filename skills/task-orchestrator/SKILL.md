---
name: task-orchestrator
description: Turn a substantial request into a bounded, evidence-producing task and route Worker and Verifier steps.
---

# Task Orchestrator

1. Restate the objective and measurable acceptance criteria.
2. Classify risk and required approval before any external or destructive action.
3. Select the smallest Worker step and set a time, tool, and action budget.
4. Persist `loops/STATE.json` before execution and append a redacted event to
   `loops/run-log.jsonl`.
5. Give the Worker only the objective, criteria, allowed tools, and evidence
   destination. Do not ask it to expose private reasoning.
6. Send the result packet to a fresh `evaluator` session using the
   `result-verifier` procedure.
7. Route `PASS` to delivery, `NEEDS_WORK` to a changed retry (maximum two), and
   `BLOCKED_EVALUATION` to the owner with the evidence and next decision.
8. Persist the terminal state and report evidence, not confidence.

## Evidence binding

Before delegating, validate the bounded request packet with
`verification/validate-task-request.sh`. Every material acceptance criterion
must have a stable ID and an evidence entry before
delegating verification. A completion claim is not evidence. The evidence must
identify the command or source, target, retrieval/execution time, and artifact
hash where an artifact exists. If a criterion cannot be evidenced, route it as
`UNKNOWN` or `BLOCKED_EVALUATION`; never upgrade it to PASS from confidence.

Worker execution packets must be validated with
`verification/validate-worker-evidence.sh`. Final reports must provide a claim
set validated by `verification/validate-claim-set.sh`; a natural-language
completion sentence alone is never a deliverable. Before delivering any final
answer, run `verification/final-answer-gate.sh` against the independent
verification result and claim set. A failed gate produces
`BLOCKED_EVALUATION`, not a best-effort success narrative.

Runtime requirement: an actual orchestrator runner must emit graph events with a
shared `graphId` for the Orchestrator, each Worker, and the fresh Verifier. The
report-only smoke runner is `verification/run-agent-orchestrator-smoke.sh`; it
must fail closed when the Gateway or agent sandbox cannot start a Worker.
