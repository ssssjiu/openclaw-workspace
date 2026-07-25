#!/usr/bin/env bash
set -u -o pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
failures=()
run_check() {
  local name="$1"; shift
  if ! "$@" >/dev/null 2>&1; then failures+=("$name"); fi
}

# Upgrade/reinstall regression harness. It is intentionally read-only: it
# never installs packages, restarts Gateway, sends Discord messages, or creates
# a TaskFlow. Detailed command output is ephemeral and discarded.
run_check config-valid openclaw config validate
run_check plugins-doctor openclaw plugins doctor
run_check hardening-intact bash "$root/verification/check-installed-hardening.sh"
run_check approval-bridge bash "$root/verification/check-approval-bridge.sh"
run_check stale-approval bash "$root/verification/test-stale-approval.sh"
run_check supply-chain bash "$root/verification/check-plugin-supply-chain.sh"
run_check security-static bash "$root/verification/run-security-static-regression.sh"

if (( ${#failures[@]} )); then
  printf '%s\n' 'APPROVAL_BRIDGE_REGRESSION_BLOCKED'
  printf ' - %s\n' "${failures[@]}"
  exit 2
fi

printf '%s\n' 'APPROVAL_BRIDGE_REGRESSION_PASS'
printf '%s\n' 'mode=read-only; external_delivery=none; mutation=none; retained_evidence=none'
