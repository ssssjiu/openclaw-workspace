name: git-push-controlled
steps:
  - id: preflight
    command: >-
      bash /home/ssssjiu/.openclaw/workspace/loops/git-push/preflight.sh
      /home/ssssjiu/.openclaw/workspace origin
      "$(git -C /home/ssssjiu/.openclaw/workspace branch --show-current)"
      /home/ssssjiu/.openclaw/workspace/loops/git-push/runs/current

  - id: approval
    command: bash /home/ssssjiu/.openclaw/workspace/loops/git-push/approval-request.sh
    approval:
      prompt: >-
        Approve pushing the exact commit, remote, and branch in the preflight
        packet. Force push, PR, deployment, deletion, restart, and credential
        changes are forbidden.
      required_approver: "discord:334304017289314307"
    stdin: $preflight.stdout

  - id: canary
    command: bash /home/ssssjiu/.openclaw/workspace/loops/git-push/canary.sh /home/ssssjiu/.openclaw/workspace/loops/git-push/runs/current
    when: $approval.approved

  - id: identity
    command: bash /home/ssssjiu/.openclaw/workspace/loops/git-push/assert-approval-identity.sh /home/ssssjiu/.openclaw/workspace/loops/git-push/runs/current
    when: $approval.approved

  - id: push
    command: env OPENCLAW_ENABLE_EXTERNAL_DELIVERY=1 bash /home/ssssjiu/.openclaw/workspace/loops/git-push/push.sh /home/ssssjiu/.openclaw/workspace/loops/git-push/runs/current
    when: $approval.approved

  - id: verify
    command: bash /home/ssssjiu/.openclaw/workspace/loops/git-push/verify.sh /home/ssssjiu/.openclaw/workspace/loops/git-push/runs/current
    when: $approval.approved

  - id: evaluator
    command: bash /home/ssssjiu/.openclaw/workspace/loops/git-push/fresh-verify.sh /home/ssssjiu/.openclaw/workspace/loops/git-push/runs/current
    when: $approval.approved

  - id: observability
    command: bash /home/ssssjiu/.openclaw/workspace/loops/git-push/collect-observability.sh /home/ssssjiu/.openclaw/workspace/loops/git-push/runs/current "${OPENCLAW_APPROVAL_FLOW_ID:-}"
    when: $approval.approved
