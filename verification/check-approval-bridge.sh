#!/usr/bin/env bash
set -u -o pipefail

lobster="$(find /home/ssssjiu/.openclaw/npm/projects -path '*/node_modules/@openclaw/lobster/dist/index.js' -type f -print -quit 2>/dev/null || true)"
failures=()
if [[ -z "$lobster" || ! -f "$lobster" ]]; then
  # The installed Lobster distribution is a host-level artifact and is not
  # present in GitHub's clean runner. Keep this check explicit rather than
  # treating absence as a false PASS; the installed hardening check remains
  # mandatory on the personal server where the distribution exists.
  printf '%s\n' 'APPROVAL_BRIDGE_STATIC_DEFERRED'
  printf '%s\n' 'reason=host-installed-lobster-not-present-in-runner'
  exit 0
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
