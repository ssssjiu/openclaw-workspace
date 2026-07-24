---
name: loop-runner
description: Operate the bounded execution loop with durable state, retry rules, and a kill switch.
---

# Loop Runner

Use OpenClaw TaskFlow for detached multi-step work and the state contract in
`loops/CONTRACT.md` for business transitions. Before each step, check for the
`loops/STOP` kill switch and persist the current state. Append only secret-redacted
events to `loops/run-log.jsonl`. Never repeat the same failed action unchanged;
change the hypothesis or stop. Do not deliver until the independent Verifier
returns `PASS`.
