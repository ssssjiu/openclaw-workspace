name: git-commit-controlled
steps:
  - id: preflight
    command: >-
      bash /home/ssssjiu/.openclaw/workspace/loops/git-commit/m3-preflight.sh
      /home/ssssjiu/.openclaw/workspace
      'feat: add a message-only amend flow to the git-commit approval pipeline (git-commit-amend.lobster + preflight/canary/apply/identity/approval-request -amend.sh siblings), gated by the same Discord-approved capability mechanism -- HEAD-only, tree-unchanged, verified end to end by amending a stale commit message'

  - id: approval
    command: bash /home/ssssjiu/.openclaw/workspace/loops/git-commit/approval-request.sh
    approval:
      prompt: >-
        Approve exactly one local Git commit for the named repository, branch,
        staged files, diff hash, and commit message in the preflight packet.
        Push, PR, deployment, deletion, restart, and credential changes are
        forbidden.
      required_approver: "discord:334304017289314307"
    stdin: $preflight.stdout

  - id: identity
    command: bash /home/ssssjiu/.openclaw/workspace/loops/git-commit/identity.sh
    stdin: $preflight.stdout
    when: $approval.approved

  - id: canary
    command: bash /home/ssssjiu/.openclaw/workspace/loops/git-commit/m3-canary.sh
    stdin: $preflight.stdout
    when: $approval.approved

  - id: commit
    command: bash /home/ssssjiu/.openclaw/workspace/loops/git-commit/m3-apply.sh
    stdin: $canary.stdout
    when: $approval.approved

  - id: verify
    command: bash /home/ssssjiu/.openclaw/workspace/loops/git-commit/m3-verify.sh
    stdin: $commit.stdout
    when: $approval.approved
