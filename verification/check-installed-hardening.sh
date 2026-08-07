#!/usr/bin/env bash
set -u -o pipefail

# Read-only guard for locally patched installed distributions. This command never
# writes evidence or changes the installation; it only detects patch drift.
lobster_root="${OPENCLAW_LOBSTER_ROOT:-/home/ssssjiu/.openclaw/npm/projects}"
lobster="$(find "$lobster_root" -path '*/node_modules/@openclaw/lobster/dist/index.js' -type f -print -quit 2>/dev/null || true)"
core="$(find "${HOME:-/var/lib/openclaw-gateway}/.nvm/versions/node" -path '*/lib/node_modules/openclaw/dist/flows-*.js' -type f -print -quit 2>/dev/null || true)"
failures=()
require_marker() {
  local label="$1" file="$2" marker="$3"
  if [[ -z "$file" || ! -f "$file" ]]; then
    failures+=("$label:installed-file-missing")
  elif ! rg -q --fixed-strings "$marker" "$file"; then
    failures+=("$label:$marker")
  fi
}

require_marker lobster "$lobster" 'function assertBoundTaskFlowRequest'
require_marker lobster "$lobster" 'BLOCKED_IDENTITY: resume requires Gateway-authenticated approval identity'
require_marker lobster "$lobster" 'BLOCKED_IDENTITY: recover requires Gateway-authenticated approval identity'
require_marker lobster "$lobster" 'assertTaskFlowOwner(boundRecord, options?.sessionKey)'
require_marker lobster "$lobster" 'function createEmbeddedEnv()'
require_marker lobster "$lobster" 'const embeddedEnvAllowlist'
require_marker lobster "$lobster" 'realpathSync'
require_marker lobster "$lobster" 'appendOrchestratorGraphEvent'
require_marker lobster "$lobster" 'async function bridgeLobsterApproval'
require_marker lobster "$lobster" 'plugin.approval.request'
require_marker lobster "$lobster" 'plugin.approval.waitDecision'
require_marker lobster "$lobster" 'approvalIdentity: normalizeGatewayApprovalIdentity(decision.resolvedBy'
require_marker lobster "$lobster" 'LOBSTER_APPROVAL_CREATED_AT_MS'
require_marker lobster "$lobster" 'LOBSTER_APPROVAL_EXPIRES_AT_MS'
require_marker lobster "$lobster" 'approvalCreatedAtMs: decision.createdAtMs'
require_marker lobster "$lobster" 'orchestrator graph log path must stay within the real gateway working directory'
require_marker lobster "$lobster" 'fsConstants.O_NOFOLLOW'
require_marker core "$core" 'function redactFlowForJson'
require_marker core "$core" 'resumeToken: "[REDACTED]"'

if (( ${#failures[@]} )); then
  printf '%s\n' 'HARDENING_DRIFT'
  printf ' - %s\n' "${failures[@]}"
  exit 2
fi

printf '%s\n' 'HARDENING_INTACT'
printf 'lobster=%s\ncore=%s\n' "$lobster" "$core"
