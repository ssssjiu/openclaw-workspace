#!/usr/bin/env bash
set -u -o pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
[[ -s "$root/contracts/APPROVAL-BROKER-RUNBOOK.md" && -x "$root/verification/approval-broker.sh" ]] || {
  printf '%s\n' 'APPROVAL_BROKER_RUNTIME_BLOCKED: contract or broker missing' >&2
  exit 2
}

if [[ "${OPENCLAW_APPROVAL_GATE:-}" == GATEWAY_VERIFIED || -n "${OPENCLAW_APPROVAL_CAPABILITY_FILE:-}" ]]; then
  printf '%s\n' 'APPROVAL_BROKER_RUNTIME_BLOCKED: approval variables must not be ambient' >&2
  exit 2
fi

printf '%s\n' 'APPROVAL_BROKER_RUNTIME_DEFERRED: Gateway/plugin capability issuer is not installed'
exit 2
