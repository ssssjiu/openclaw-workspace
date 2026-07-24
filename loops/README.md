# Durable execution state

This directory is the small, explicit state boundary for long-running work.
OpenClaw TaskFlow remains the runtime owner of detached child tasks; these files
hold the minimum portable contract needed to resume or audit a run.

- `STATE.json`: current step, status, attempt count, owner, and evidence paths.
- `run-log.jsonl`: append-only, secret-redacted lifecycle events.
- `STOP`: create this file to request a safe stop before the next mutation.
- `CONTRACT.md`: the state machine and stopping rules used by the Orchestrator.

The default rollout is report-only. Mutation, external delivery, credential use,
and privilege changes require an explicit owner approval checkpoint.
