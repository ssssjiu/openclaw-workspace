name: git-commit-controlled
steps:
  - id: preflight
    command: >-
      bash /home/ssssjiu/.openclaw/workspace/loops/git-commit/m3-preflight.sh
      /home/ssssjiu/.openclaw/workspace
      'fix: make fresh-evaluator prompts in repository-file-change/git-commit/git-push name their exact expected JSON shape (status/checks/requiredFixes/summary, no other field names) -- gpt-oss:20b live-invented its own flat schema against the vague repository-file-change prompt and got correctly rejected by BLOCKED_EVALUATION; tightening the prompt is the fix, not loosening the parser'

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
