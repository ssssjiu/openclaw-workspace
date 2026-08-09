name: git-commit-amend-controlled
steps:
  - id: preflight
    command: >-
      bash /home/ssssjiu/.openclaw/workspace/loops/git-commit/m3-preflight-amend.sh
      /home/ssssjiu/.openclaw/workspace
      'fix: sanitize code-lsp plugin nvm-version-pinned paths to resolve dynamically (PATH lookup for node/pyright-langserver, process.execPath-derived global node_modules for the TS proxy) so it survives nvm upgrades -- live-verified LSP initialize handshake still resolves tsserver correctly'

  - id: approval
    command: bash /home/ssssjiu/.openclaw/workspace/loops/git-commit/approval-request-amend.sh
    approval:
      prompt: >-
        Approve exactly one HEAD commit MESSAGE amend (tree must stay
        unchanged) for the named repository, branch, expected HEAD sha,
        previous message, and new commit message in the preflight packet.
        Push, PR, deployment, deletion, restart, credential changes, and any
        tree change are forbidden.
      required_approver: "discord:334304017289314307"
    stdin: $preflight.stdout

  - id: identity
    command: bash /home/ssssjiu/.openclaw/workspace/loops/git-commit/identity-amend.sh
    stdin: $preflight.stdout
    when: $approval.approved

  - id: canary
    command: bash /home/ssssjiu/.openclaw/workspace/loops/git-commit/m3-canary-amend.sh
    stdin: $preflight.stdout
    when: $approval.approved

  - id: commit
    command: bash /home/ssssjiu/.openclaw/workspace/loops/git-commit/m3-apply-amend.sh
    stdin: $canary.stdout
    when: $approval.approved

  - id: verify
    command: bash /home/ssssjiu/.openclaw/workspace/loops/git-commit/m3-verify.sh
    stdin: $commit.stdout
    when: $approval.approved
