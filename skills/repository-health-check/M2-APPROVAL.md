# M2 Approval Workflow

`loops/repository-health-check/health-check-m2.lobster` adds an explicit human
approval checkpoint after report collection.

## State contract

```text
collect → WAITING_APPROVAL → post_approval_verify → SUCCEEDED
                         ↘ rejected/cancelled → BLOCKED
```

The approval step receives the report output as evidence. Approval does not
grant general permission: it only authorizes the named post-approval step.
The post-approval step remains report verification and has no external side
effect.

## Execution policy

- Run through the Gateway `tools.invoke` Lobster tool.
- Include `flowControllerId: repository-health-check/m2-approval`.
- Persist the returned `resumeToken` and `flowId` without exposing secrets.
- Do not resume with `approve: true` unless the owner explicitly approves the
  exact prompt and evidence shown in the approval response.
- On rejection, resume with `approve: false` and record `BLOCKED`.
