name: taskflow-ops-dedicated-test
steps:
  - id: preflight
    command: bash /home/ssssjiu/.openclaw/workspace/verification/taskflow-test/preflight.sh

  - id: approval
    command: printf '{"approvalReady":true}\n'
    approval:
      prompt: >-
        Approve the dedicated TaskFlow operations test flow. It writes evidence
        only under verification/taskflow-test-runs and performs no application,
        Git, external delivery, restart, install, push, or deployment action.
      required_approver: "discord:334304017289314307"
    stdin: $preflight.stdout

  - id: scenarios
    command: bash /home/ssssjiu/.openclaw/workspace/verification/taskflow-test/run-scenarios.sh
    stdin: $preflight.stdout
    when: $approval.approved
