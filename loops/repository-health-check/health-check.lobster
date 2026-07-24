name: repository-health-check
steps:
  - id: collect
    command: bash .openclaw/workspace/loops/repository-health-check/run.sh

  - id: assert_pass
    command: bash .openclaw/workspace/loops/repository-health-check/assert-pass.sh
    stdin: $collect.stdout
