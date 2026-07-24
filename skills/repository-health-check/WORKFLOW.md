# Lobster workflow

The report-only workflow is `loops/repository-health-check/health-check.lobster`.

It has two deterministic steps:

1. `collect`: execute the read-only health runner and create evidence.
2. `assert_pass`: read the runner envelope and fail the pipeline unless the
   generated report status is `PASS`.

The workflow does not send messages, install plugins, restart Gateway, modify
Git state, or perform deployment.

## Independent verification

Lobster's `assert_pass`/`post_approval_verify` steps are deterministic smoke
checks, not independent evaluation. After the workflow completes, the outer
orchestrator must run:

```bash
bash loops/repository-health-check/fresh-verify.sh \
  loops/repository-health-check/runs/<runId>
```

This copies only the secret-redacted packet and evidence into the evaluator's
read-only workspace, starts a fresh evaluator session, validates the returned
verification contract, and stores `evaluator.raw.json` plus
`evaluator-result.json` beside the run evidence. Do not call `openclaw agent`
from inside a Lobster step; that nests Gateway calls and can deadlock.
