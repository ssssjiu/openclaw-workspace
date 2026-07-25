name: git-commit-rollback-controlled
steps:
  - id: preflight
    command: >-
      bash /home/ssssjiu/.openclaw/workspace/loops/git-commit/rollback-preflight.sh
      /home/ssssjiu/.openclaw/workspace/loops/git-commit/runs/20260722T194045Z

  - id: approval
    command: printf '{"approvalReady":true}\n'
    approval:
      prompt: >-
        Approve one local revert commit for the exact approved commit hash in
        the rollback packet. Force reset, push, PR, deployment, deletion,
        restart, and credential changes are forbidden.
      required_approver: "discord:334304017289314307"
    stdin: $preflight.stdout

  - id: rollback
    command: >-
      bash /home/ssssjiu/.openclaw/workspace/loops/git-commit/rollback.sh
      /home/ssssjiu/.openclaw/workspace/loops/git-commit/runs/20260722T194045Z
    when: $approval.approved

  - id: verify
    command: >-
      bash /home/ssssjiu/.openclaw/workspace/loops/git-commit/rollback-verify.sh
      /home/ssssjiu/.openclaw/workspace/loops/git-commit/runs/20260722T194045Z
    when: $approval.approved
