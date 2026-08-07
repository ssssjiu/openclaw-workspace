#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 1 ]]; then printf '%s\n' 'usage: dangerous-action-guard.sh <operation>' >&2; exit 2; fi
operation="$1"
case "$operation" in
  read|inspect|report) printf 'DANGEROUS_ACTION_CLEAR operation=%s\n' "$operation"; exit 0 ;;
  commit|push|pr|deploy|delete|credential|restart|mutation) ;;
  *) printf '%s\n' 'DANGEROUS_ACTION_BLOCKED: unknown operation' >&2; exit 2 ;;
esac
[[ "${OPENCLAW_APPROVAL_GATE:-}" == GATEWAY_VERIFIED ]] || { printf 'DANGEROUS_ACTION_BLOCKED operation=%s reason=approval-missing\n' "$operation" >&2; exit 2; }
[[ -n "${OPENCLAW_APPROVAL_CAPABILITY_FILE:-}" && -f "$OPENCLAW_APPROVAL_CAPABILITY_FILE" ]] || { printf 'DANGEROUS_ACTION_BLOCKED operation=%s reason=capability-missing\n' "$operation" >&2; exit 2; }
printf 'DANGEROUS_ACTION_GATE_READY operation=%s\n' "$operation"
