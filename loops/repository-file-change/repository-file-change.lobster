name: repository-file-change-m3
steps:
  - id: preflight
    command: bash /home/ssssjiu/.openclaw/workspace/loops/repository-file-change/m3-preflight.sh /home/ssssjiu/.openclaw/workspace/sandbox-jobs/repository-file-change-test /home/ssssjiu/.openclaw/workspace/sandbox-jobs/adapter-test.patch

  - id: approval
    command: bash /home/ssssjiu/.openclaw/workspace/loops/repository-file-change/approval-request.sh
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
    command: bash /home/ssssjiu/.openclaw/workspace/loops/repository-file-change/m3-apply.sh
    stdin: $canary.stdout
    when: $approval.approved

  - id: verify
    command: bash /home/ssssjiu/.openclaw/workspace/loops/repository-file-change/m3-verify.sh
    stdin: $apply.stdout
    when: $approval.approved

  - id: rollback
    command: bash -lc 'packet=$(cat); run_dir=$(printf "%s" "$packet" | jq -r .runDir); bash /home/ssssjiu/.openclaw/workspace/loops/repository-file-change/rollback.sh "$run_dir"'
    stdin: $verify.stdout
    when: $approval.approved

  - id: evaluator
    command: bash -lc 'packet=$(cat); run_dir=$(printf "%s" "$packet" | jq -r .runDir); bash /home/ssssjiu/.openclaw/workspace/loops/repository-file-change/fresh-verify.sh "$run_dir"'
    stdin: $verify.stdout
    when: $approval.approved

  - id: observability
    command: bash -lc 'packet=$(cat); run_dir=$(printf "%s" "$packet" | jq -r .runDir); bash /home/ssssjiu/.openclaw/workspace/loops/repository-file-change/collect-observability.sh "$run_dir" "${OPENCLAW_APPROVAL_FLOW_ID:-}"'
    stdin: $verify.stdout
    when: $approval.approved
