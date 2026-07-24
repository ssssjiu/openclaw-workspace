name: repository-health-check-l2
steps:
  - id: collect
    command: bash .openclaw/workspace/loops/repository-health-check/run.sh

  - id: manifest
    command: bash .openclaw/workspace/loops/repository-health-check/approval-manifest.sh
    stdin: $collect.stdout

  - id: approval
    approval: >-
      Approve the L2 Repository Health Check handoff? The next step only
      verifies the generated report; no external message, restart, install,
      commit, deployment, or destructive action will run.
    stdin: $manifest.stdout

  - id: post_approval_verify
    command: bash .openclaw/workspace/loops/repository-health-check/l2-approval.sh
    stdin: $manifest.stdout
    when: $approval.approved
