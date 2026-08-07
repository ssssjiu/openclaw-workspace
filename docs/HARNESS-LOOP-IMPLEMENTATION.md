# Harness and loop implementation map

This document records how the workspace applies the external harness and loop
engineering guidance. It is an implementation map, not a claim that an agent
worker's completion message is proof of success.

## Source principles

- [Anthropic: Effective harnesses for long-running agents](https://www.anthropic.com/engineering/effective-harnesses-for-long-running-agents)
  requires explicit initialization, incremental work, durable progress artifacts,
  and deterministic testing across context windows.
- [Anthropic: Harness design for long-running application development](https://www.anthropic.com/engineering/harness-design-long-running-apps)
  separates planning, generation, and evaluation and uses a contract before a
  sprint starts.
- [OpenAI: Harness engineering](https://openai.com/index/harness-engineering/)
  treats repository structure, evidence, and verification as part of the agent
  environment rather than as prompt decoration.
- [Addy Osmani: Loop Engineering](https://addyosmani.com/blog/loop-engineering/)
  requires a discover/select/execute/verify/persist/stop loop with an independent
  verifier.
- [OpenClaw: Agent loop](https://docs.openclaw.ai/concepts/agent-loop),
  [Task Flow](https://docs.openclaw.ai/automation/taskflow), and
  [Lobster](https://docs.openclaw.ai/tools/lobster) provide the native inner
  loop, durable flow state, and deterministic approval/resume boundary.

## Local mapping

| Harness/loop concern | Workspace implementation | Required proof |
| --- | --- | --- |
| initialization and clean handoff | `loops/HARNESS-STATE.json`, `loops/init-harness.sh`, `loops/progress.md` | init and handoff checks |
| bounded objective | `contracts/task-request.schema.json`, `skills/task-orchestrator/SKILL.md` | request validation |
| worker/evaluator separation | `loops/*/fresh-verify.sh`, evaluator graph binding | fresh verifier PASS |
| deterministic pipeline | `loops/*/*.lobster`, `verification/gateway-approval-capability-bridge.sh` | Lobster E2E |
| durable state and restart safety | `loops/STATE.json`, Task Flow, recovery scanners | restart/recovery regression |
| budget and stop control | `verification/check-loop-budget.sh`, `loops/STOP` checks | budget/kill-switch tests |
| approval and mutation boundary | broker, identity, target/evidence hashes, mutation gate | Discord allow-once E2E |
| report-only heartbeat | `verification/run-heartbeat-safety-check.sh` | zero-mutation heartbeat PASS |
| public reproducibility | `distribution/README.md`, generated package checks | preflight and clean-room PASS |

## Non-negotiable execution rule

The Worker may produce artifacts and evidence, but it may not establish its own
completion. A fresh Verifier must inspect the criteria and evidence. Missing,
stale, contradictory, or unhashable evidence is `BLOCKED_EVALUATION`.

The initializer and progress files are handoff metadata only. They do not grant
authority, bypass approval, or convert an `UNKNOWN` result into `PASS`.

## Promotion stages

1. L1: report-only heartbeat and read-only audits.
2. L2: one approved temporary-file mutation with rollback evidence.
3. L3: adapter-specific mutation only after a separate approval, target binding,
   fresh verifier, and rollback contract.

Promotion is per adapter. Passing the L2 demo does not authorize Git push, PR,
deployment, deletion, credential changes, or plugin installation.
