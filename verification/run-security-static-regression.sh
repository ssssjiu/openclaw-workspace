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
require 'verification/validate-task-request.sh' 'REQUEST_INTAKE_BLOCKED'
require 'verification/validate-worker-evidence.sh' 'WORKER_EVIDENCE_BLOCKED'
require 'verification/validate-claim-set.sh' 'CLAIM_COVERAGE_BLOCKED'
require 'verification/final-answer-gate.sh' 'BLOCKED_EVALUATION'
require 'verification/run-agent-orchestrator-smoke.sh' 'Verifier did not return an evidence-backed PASS contract'

for schema in \
  contracts/claim-evidence.schema.json \
  contracts/tool-execution-evidence.schema.json \
  contracts/freshness-evidence.schema.json \
  verification/BASELINE-20260725.json; do
  jq empty "$root/$schema" >/dev/null 2>&1 || failures+=("$schema:invalid-json")
done

bash "$root/verification/hallucination-negative-regression.sh" >/dev/null 2>&1 \
  || failures+=("hallucination-negative-regression")
bash "$root/verification/test-fake-approval.sh" >/dev/null 2>&1 \
  || failures+=("fake-approval-regression")
bash "$root/verification/test-wrong-flow-resume.sh" >/dev/null 2>&1 \
  || failures+=("wrong-flow-regression")
lobster_root="${OPENCLAW_LOBSTER_ROOT:-/home/ssssjiu/.openclaw/npm/projects}"
if find "$lobster_root" -path '*/node_modules/@openclaw/lobster/dist/index.js' -type f -print -quit 2>/dev/null | grep -q .; then
  bash "$root/verification/check-approval-bridge.sh" >/dev/null 2>&1 \
    || failures+=("approval-bridge-static")
else
  printf '%s\n' 'APPROVAL_BRIDGE_STATIC_DEFERRED: host-installed Lobster is unavailable in this runner' >&2
fi
bash "$root/verification/test-request-intake.sh" >/dev/null 2>&1 \
  || failures+=("request-intake-regression")
bash "$root/verification/test-worker-evidence-gate.sh" >/dev/null 2>&1 \
  || failures+=("worker-evidence-regression")
bash "$root/verification/test-claim-coverage.sh" >/dev/null 2>&1 \
  || failures+=("claim-coverage-regression")
bash "$root/verification/test-final-answer-gate.sh" >/dev/null 2>&1 \
  || failures+=("final-answer-gate-regression")
bash "$root/verification/test-no-unconditional-pass.sh" >/dev/null 2>&1 \
  || failures+=("unconditional-pass-regression")
require 'verification/validate-gateway-health-evidence.sh' 'GATEWAY_HEALTH_EVIDENCE_BLOCKED'

if (( ${#failures[@]} )); then
  printf '%s\n' 'SECURITY_STATIC_REGRESSION_BLOCKED'
  printf ' - %s\n' "${failures[@]}"
  exit 2
fi

printf '%s\n' 'SECURITY_STATIC_REGRESSION_PASS'
