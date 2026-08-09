# Goal: audit and promote the OpenClaw harness safely

Paste the following as a new `/goal` in the owner-facing OpenClaw session:

```text
Audit the current OpenClaw workspace against docs/HARNESS-LOOP-IMPLEMENTATION.md
and the linked first-party Agent Loop, Task Flow, Lobster, sandbox, harness, and
loop-engineering documents. Work in one bounded feature at a time.

At the start of every context window:
1. Run `bash loops/init-harness.sh`.
2. Read `loops/HARNESS-STATE.json`, `loops/HARNESS-FEATURES.json`, and
   `loops/progress.md`.
3. Run `bash verification/run-harness-loop-audit.sh`.
4. Select exactly one feature whose evidence is missing or stale.

For each selected feature:
- write objective, acceptance criteria, risk, target, and evidence paths first;
- execute only the smallest bounded Worker step;
- persist state before any mutation;
- require a fresh Verifier to inspect artifacts and deterministic checks;
- use PASS, NEEDS_WORK, UNKNOWN, or BLOCKED_EVALUATION explicitly;
- request native Discord allow-once approval before risky mutation;
- never infer success from a Worker message or an LLM confidence statement;
- stop on timeout, permission/credential failure, stale evidence, target/hash
  mismatch, Gateway restart, context overflow, or budget exhaustion.

Do not install external harness frameworks. Do not enable self-modifying skills.
Do not commit, push, create a PR, deploy, delete, restart, install plugins, or
change credentials unless that exact operation has its own approval contract.

Finish only when the selected feature has a fresh independent PASS, rollback or
no-mutation evidence, and a redacted progress update. Then run the full
completion audit; a missing protected runtime artifact is BLOCKED, not PASS.
```

This goal is deliberately an audit-and-promotion loop. It does not grant new
authority and it does not authorize automatic M2/M3 promotion.
