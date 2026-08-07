name: live-approval-e2e-temporary
steps:
  - id: preflight
    command: >-
      bash -lc 'qa_root="${OPENCLAW_QA_ROOT:-/opt/openclaw-qa-live}";
      bash "$qa_root/verification/live-approval-preflight.sh"'

  - id: approval
    command: >-
      bash -lc 'qa_root="${OPENCLAW_QA_ROOT:-/opt/openclaw-qa-live}";
      source "$qa_root/verification/runtime-config.sh";
      OPENCLAW_APPROVAL_WORKFLOW_FILE="$qa_root/verification/live-approval-e2e.lobster"
      bash "$qa_root/verification/build-approval-request.sh" workflow-run
      "$OPENCLAW_APPROVER_ID"'
    approval: required
    stdin: $preflight.stdout

  - id: apply
    command: >-
      bash -lc 'qa_root="${OPENCLAW_QA_ROOT:-/opt/openclaw-qa-live}";
      bash "$qa_root/verification/live-approval-apply.sh"'
    stdin: $preflight.stdout
    when: $approval.approved

  - id: verify
    command: >-
      bash -lc 'qa_root="${OPENCLAW_QA_ROOT:-/opt/openclaw-qa-live}";
      bash "$qa_root/verification/live-approval-verify.sh"'
    stdin: $apply.stdout
    when: $approval.approved

  - id: fresh_verify
    command: >-
      bash -lc 'qa_root="${OPENCLAW_QA_ROOT:-/opt/openclaw-qa-live}";
      bash "$qa_root/verification/live-approval-fresh-verify.sh"'
    stdin: $verify.stdout
    when: $approval.approved

  - id: evidence_ledger
    command: >-
      bash -lc 'qa_root="${OPENCLAW_QA_ROOT:-/opt/openclaw-qa-live}";
      bash "$qa_root/verification/record-live-approval-ledger.sh"'
    stdin: $fresh_verify.stdout
    when: $approval.approved

  - id: rollback
    command: >-
      bash -lc 'qa_root="${OPENCLAW_QA_ROOT:-/opt/openclaw-qa-live}";
      bash "$qa_root/verification/live-approval-rollback.sh"'
    stdin: $evidence_ledger.stdout
    when: $approval.approved
