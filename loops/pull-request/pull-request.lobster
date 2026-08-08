name: pull-request-controlled
steps:
  - id: preflight
    command: bash /home/ssssjiu/.openclaw/workspace/loops/pull-request/preflight.sh /home/ssssjiu/.openclaw/workspace master test/pull-request-adapter-fixture 'Approval-bound pull request (adapter test fixture)' /home/ssssjiu/.openclaw/workspace/loops/pull-request/runs/current
  - id: approval
    command: bash /home/ssssjiu/.openclaw/workspace/loops/pull-request/approval-request.sh
    approval:
      prompt: >-
        Approve creation of exactly one GitHub PR for the repository, base/head,
        commit, and title in the preflight packet. Merge, deploy, delete,
        restart, and credential changes are forbidden.
      required_approver: "discord:334304017289314307"
    stdin: $preflight.stdout
  - id: identity
    command: bash /home/ssssjiu/.openclaw/workspace/loops/pull-request/assert-approval-identity.sh /home/ssssjiu/.openclaw/workspace/loops/pull-request/runs/current
    when: $approval.approved
  - id: canary
    command: bash /home/ssssjiu/.openclaw/workspace/loops/pull-request/canary.sh /home/ssssjiu/.openclaw/workspace/loops/pull-request/runs/current
    when: $approval.approved
  - id: create
    command: env OPENCLAW_ENABLE_EXTERNAL_DELIVERY=1 bash /home/ssssjiu/.openclaw/workspace/loops/pull-request/create.sh /home/ssssjiu/.openclaw/workspace/loops/pull-request/runs/current
    when: $approval.approved
  - id: verify
    command: bash /home/ssssjiu/.openclaw/workspace/loops/pull-request/verify.sh /home/ssssjiu/.openclaw/workspace/loops/pull-request/runs/current
    when: $approval.approved
  - id: rollback
    command: env OPENCLAW_ENABLE_EXTERNAL_DELIVERY=1 bash /home/ssssjiu/.openclaw/workspace/loops/pull-request/rollback.sh /home/ssssjiu/.openclaw/workspace/loops/pull-request/runs/current
    when: $approval.approved
