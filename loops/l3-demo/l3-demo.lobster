name: l3-demo-controlled-mutation
steps:
  - id: preflight
    command: bash /home/ssssjiu/.openclaw/workspace/loops/l3-demo/preflight.sh

  - id: approval
    command: printf '{"approvalReady":true}\n'
    approval:
      prompt: >-
        Approve L3 controlled mutation for the exact target and hashes in the
        preflight packet? This permits only the named workspace file to pass
        through canary and final mutation; no external delivery, restart,
        install, commit, push, deployment, or deletion is permitted.
      # OpenClaw's Discord approval runtime supplies the authenticated principal
      # in this envelope. The identity script canonicalizes it back to the
      # contract value before any mutation step can run.
      required_approver: "discord:334304017289314307"
    stdin: $preflight.stdout

  - id: identity
    command: bash /home/ssssjiu/.openclaw/workspace/loops/l3-demo/assert-approval-identity.sh
    stdin: $preflight.stdout
    when: $approval.approved

  - id: canary
    command: bash /home/ssssjiu/.openclaw/workspace/loops/l3-demo/canary.sh
    stdin: $preflight.stdout
    when: $approval.approved

  - id: apply
    command: bash /home/ssssjiu/.openclaw/workspace/loops/l3-demo/apply.sh
    stdin: $preflight.stdout
    when: $approval.approved

  - id: verify
    command: bash /home/ssssjiu/.openclaw/workspace/loops/l3-demo/verify.sh
    stdin: $preflight.stdout
    when: $approval.approved

  - id: rollback
    command: >-
      bash -lc 'packet=$(cat); run_id=$(printf "%s" "$packet" | jq -r .runId);
      bash /home/ssssjiu/.openclaw/workspace/loops/l3-demo/rollback.sh "$run_id"'
    stdin: $verify.stdout
    when: $approval.approved

  - id: evaluator
    command: >-
      bash -lc 'packet=$(cat); run_id=$(printf "%s" "$packet" | jq -r .runId);
      bash /home/ssssjiu/.openclaw/workspace/loops/l3-demo/fresh-verify.sh
      /home/ssssjiu/.openclaw/workspace/loops/l3-demo/runs/$run_id'
    stdin: $verify.stdout
    when: $approval.approved

  - id: observability
    command: >-
      bash -lc 'packet=$(cat); run_id=$(printf "%s" "$packet" | jq -r .runId);
      bash /home/ssssjiu/.openclaw/workspace/loops/l3-demo/collect-observability.sh
      /home/ssssjiu/.openclaw/workspace/loops/l3-demo/runs/$run_id
      "${LOBSTER_APPROVAL_FLOW_ID:-}"'
    stdin: $verify.stdout
    when: $approval.approved
