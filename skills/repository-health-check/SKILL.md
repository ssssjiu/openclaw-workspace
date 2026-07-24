---
name: repository-health-check
description: Run the read-only OpenClaw repository and runtime health report.
---

# Repository Health Check

## Authority

This skill is report-only. It must not modify files, Git state, plugins,
credentials, Gateway state, external services, or user-facing channels.

## Procedure

1. Read `loops/STOP` before execution. If present, stop.
2. Run `loops/repository-health-check/run.sh`.
3. Read the generated `report.md` and `checks.tsv`.
4. Treat Gateway probe failure as `NEEDS_WORK`; never invent a healthy result.
5. Report the run ID, final status, evidence directory, and failed or warned checks.

## Completion contract

The task is complete only when a run directory contains:

- `checks.tsv`
- `report.md`
- `result.env`
- one output file per check

Do not claim that the Gateway is healthy unless the Gateway check actually passes.
