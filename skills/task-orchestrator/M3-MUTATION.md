# M3 mutation procedure

```text
PREFLIGHT → WAITING_APPROVAL → SNAPSHOT → CANARY → APPLY → VERIFY
                                      └──────── failure → ROLLBACK
```

- The target must be explicitly named and remain inside the approved workspace.
- Preflight records target, criteria, workflow hashes, and a snapshot before approval.
- Every mutating step revalidates the exact target path, snapshot path, criteria
  hash, and workflow hash; a forwarded or tampered packet is rejected.
- Canary is a small observable mutation; full apply is refused without canary state.
- Verification validates the resulting state, apply artifact, and criteria, and
  automatically restores the snapshot on mismatch.
- After deterministic verification, an outer fresh evaluator must inspect the
  redacted packet and evidence. Only `PASS` succeeds.
- Any mismatch, permission error, credential issue, or external-state error stops the flow.
- Rollback uses only the run snapshot.
- Approval requires owner identity `discord:334304017289314307`; the resume
  integration must provide the matching Lobster approval identity before
  production use.
- M3 does not imply permission to send, publish, deploy, push, delete, install,
  restart, or change credentials. Those actions require separate contracts.
