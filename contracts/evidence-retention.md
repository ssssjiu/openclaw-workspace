# Evidence Retention Policy

Detailed execution artifacts are ephemeral by default. Store them under a
run-specific temporary directory, use them for Worker/Verifier evaluation, and
remove them after the final receipt is written.

The final receipt is the only retained runtime artifact. It must contain the
final status, flow ID, approval identity, target, relevant SHA-256 values,
evaluator/rollback statuses, timestamp, and the temporary artifact cleanup
result. Without that receipt, later claims are `UNKNOWN`.

Never retain approval tokens, raw Discord payloads, evaluator transcripts, or
unredacted Gateway logs in the repository. Cleanup must use exact run paths;
wildcard or workspace-wide deletion is forbidden.
