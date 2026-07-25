name: repository-file-change-l3
steps:
  - id: preflight
    command: bash /home/ssssjiu/.openclaw/workspace/loops/repository-file-change/l3-preflight.sh /home/ssssjiu/.openclaw/workspace/sandbox-jobs/repository-file-change-test /home/ssssjiu/.openclaw/workspace/sandbox-jobs/adapter-test.patch

  - id: approval
    command: printf '{"approvalReady":true}\n'
    approval:
      prompt: >-
        Approve the exact repository-file-change packet. This permits only the
        named tracked files and patch hash to be applied to the Git index; no
        commit, push, PR, deployment, deletion, restart, or credential change.
      required_approver: "discord:334304017289314307"
    stdin: $preflight.stdout

  - id: identity
    command: bash /home/ssssjiu/.openclaw/workspace/loops/repository-file-change/assert-approval-identity.sh
    stdin: $preflight.stdout
    when: $approval.approved

  - id: canary
    command: bash /home/ssssjiu/.openclaw/workspace/loops/repository-file-change/canary.sh
    stdin: $preflight.stdout
    when: $approval.approved

  - id: apply
    command: bash /home/ssssjiu/.openclaw/workspace/loops/repository-file-change/l3-apply.sh
    stdin: $canary.stdout
    when: $approval.approved

  - id: verify
    command: bash /home/ssssjiu/.openclaw/workspace/loops/repository-file-change/l3-verify.sh
    stdin: $apply.stdout
    when: $approval.approved
