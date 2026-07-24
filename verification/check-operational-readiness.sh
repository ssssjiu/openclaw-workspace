#!/usr/bin/env bash
set -u -o pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
failures=()
run_check() {
  local label="$1"; shift
  if ! "$@" >/dev/null 2>&1; then failures+=("$label"); fi
}

run_check static-regression bash "$root/verification/run-security-static-regression.sh"
run_check discord-isolation bash "$root/verification/check-discord-isolation.sh"
run_check installed-hardening bash "$root/verification/check-installed-hardening.sh"
run_check plugin-supply-chain bash "$root/verification/check-plugin-supply-chain.sh"
run_check agent-graph-runtime bash "$root/verification/validate-agent-orchestrator-runtime.sh" "$root/loops/run-log.jsonl"
run_check config-valid openclaw config validate
run_check-plugins() { openclaw plugins doctor >/dev/null 2>&1; }
run_check plugins-doctor run_check-plugins
run_check gateway-health openclaw gateway health

critical="$(openclaw security audit --json 2>/dev/null | jq -r '.summary.critical // -1' 2>/dev/null || printf '%s' '-1')"
[[ "$critical" == "0" ]] || failures+=("security-audit-critical=$critical")

if (( ${#failures[@]} )); then
  printf 'OPERATIONAL_READINESS_BLOCKED\n'
  printf ' - %s\n' "${failures[@]}"
  exit 2
fi

printf 'OPERATIONAL_READINESS_PASS\n'
printf 'checks=static,discord,hardening,supply-chain,agent-graph,config,plugins,gateway,security-critical\n'
