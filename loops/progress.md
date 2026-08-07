# Harness progress

This file is a compact cross-context handoff. It is not an approval record.

## Current state

- The native Gateway/Lobster approval bridge is the authority for allow-once
  decisions.
- Workers produce evidence; fresh evaluators decide whether evidence is usable.
- Heartbeat remains report-only and automatic resume is disabled.
- Public packages must contain no personal paths, identities, or credentials.

## Next session protocol

1. Run `bash loops/init-harness.sh`.
2. Run `bash verification/run-harness-loop-audit.sh`.
3. Read `loops/HARNESS-FEATURES.json` and select one bounded feature.
4. Read the relevant adapter contract before executing anything.
5. Stop on permission, credential, timeout, stale-evidence, or target mismatch.
6. Append only redacted status and evidence paths here after verification.

## Last verified direction

Do not broaden autonomy from a passing demo. Any new adapter requires its own
preflight, approval binding, fresh evaluator, rollback, and regression evidence.
