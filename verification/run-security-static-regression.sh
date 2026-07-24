#!/usr/bin/env bash
set -u -o pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
failures=()
require() {
  local file="$1" marker="$2"
  rg -q --fixed-strings "$marker" "$root/$file" || failures+=("$file:$marker")
}

require 'contracts/validate-approval-identity.sh' 'assertion payload fields do not match identity envelope'
require 'verification/evaluator-contract.sh' 'manifest file resolves outside run directory'
require 'loops/l3-demo/rollback.sh' 'snapshot resolves outside L3 run directory'
require 'loops/repository-file-change/apply.sh' 'BLOCKED_TOCTOU: repository changed after preflight/canary'
require 'loops/git-commit/apply.sh' 'BLOCKED_SCOPE: repository outside approved workspace'
require 'loops/git-push/push.sh' 'BLOCKED_EXTERNAL_DELIVERY: git-push is disabled by default'
require 'loops/git-push/push.sh' 'BLOCKED_COMMIT: approved commit is not present locally'
require 'verification/check-installed-hardening.sh' 'const embeddedEnvAllowlist'
require 'verification/check-plugin-supply-chain.sh' 'integrity-missing'
require 'contracts/UPGRADE-REAPPLY-RUNBOOK.md' 'HARDENING_DRIFT'
require 'contracts/UPGRADE-REAPPLY-RUNBOOK.md' 'Gateway를 시작하지 않는다'
require 'verification/validate-agent-orchestrator-runtime.sh' 'invalid, unsafe, or malformed agent graph event'
require 'verification/check-discord-isolation.sh' 'DISCORD_ISOLATION_INTACT'
require 'verification/check-agent-graph-hook.sh' 'AGENT_GRAPH_HOOK_INTACT'

if (( ${#failures[@]} )); then
  printf '%s\n' 'SECURITY_STATIC_REGRESSION_BLOCKED'
  printf ' - %s\n' "${failures[@]}"
  exit 2
fi

printf '%s\n' 'SECURITY_STATIC_REGRESSION_PASS'
