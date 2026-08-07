#!/usr/bin/env bash
set -u -o pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
failures=()
if ! systemctl is-active openclaw-gateway.service >/dev/null 2>&1 \
  && ! systemctl --user is-active openclaw-gateway.service >/dev/null 2>&1; then
  failures+=(gateway-inactive)
fi
systemctl is-active openclaw-broker.service >/dev/null 2>&1 || failures+=(broker-inactive)
if sudo -n test -S /run/openclaw-broker/broker.sock >/dev/null 2>&1; then
  :
elif ! systemctl is-active openclaw-broker.service >/dev/null 2>&1; then
  failures+=(broker-socket-unavailable)
fi
bash "$root/verification/plugin-integration-preflight.sh" >/dev/null 2>&1 || failures+=(plugin-bridge)
bash "$root/verification/check-approval-bridge.sh" >/dev/null 2>&1 || failures+=(approval-bridge)
bash "$root/verification/test-stale-approval.sh" >/dev/null 2>&1 || failures+=(stale-approval)
bash "$root/verification/scan-loop-state-recovery.sh" "$root/loops" >/dev/null 2>&1 || failures+=(loop-recovery)

if (( ${#failures[@]} )); then
  printf 'SAFETY_MONITOR_BLOCKED failures=%s\n' "$(IFS=,; printf '%s' "${failures[*]}")"
  exit 2
fi
printf '%s\n' 'SAFETY_MONITOR_PASS'
