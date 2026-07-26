#!/usr/bin/env bash
set -u -o pipefail

lobster_root="${OPENCLAW_LOBSTER_ROOT:-/home/ssssjiu/.openclaw/npm/projects}"
lobster="$(find "$lobster_root" -path '*/node_modules/@openclaw/lobster/dist/index.js' -type f -print -quit 2>/dev/null || true)"
failures=()
if [[ -z "$lobster" || ! -f "$lobster" ]]; then
  # The installed Lobster distribution is a host-level artifact and is not
  # present in GitHub's clean runner. This is not a successful verification:
  # the caller must handle the non-zero result as deferred/unavailable.
  printf '%s\n' 'APPROVAL_BRIDGE_STATIC_DEFERRED'
  printf '%s\n' 'reason=host-installed-lobster-not-present-in-runner'
  exit 2
fi
for marker in \
  'async function bridgeLobsterApproval' \
  'plugin.approval.request' \
  'plugin.approval.waitDecision' \
  'normalizeGatewayApprovalIdentity(decision.resolvedBy' \
  'LOBSTER_APPROVAL_CREATED_AT_MS' \
  'LOBSTER_APPROVAL_EXPIRES_AT_MS' \
  'approvalCreatedAtMs: decision.createdAtMs' \
  'turnSourceTo:' \
  'BLOCKED_IDENTITY: resume requires Gateway-authenticated approval identity'; do
  [[ -z "$lobster" ]] || rg -q --fixed-strings "$marker" "$lobster" || failures+=("missing:$marker")
done

if (( ${#failures[@]} )); then
  printf '%s\n' 'APPROVAL_BRIDGE_STATIC_BLOCKED'
  printf ' - %s\n' "${failures[@]}"
  exit 2
fi
printf '%s\n' 'APPROVAL_BRIDGE_STATIC_PASS'
printf 'lobster=%s\n' "$lobster"
