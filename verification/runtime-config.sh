#!/usr/bin/env bash
set -u -o pipefail
runtime_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ -n "${OPENCLAW_RUNTIME_CONFIG:-}" ]]; then
  runtime_config="$OPENCLAW_RUNTIME_CONFIG"
elif [[ -f /etc/openclaw/runtime.json ]]; then
  # Tool subprocesses may receive a sanitized environment. Prefer the
  # privileged runtime contract when it is present instead of the example
  # placeholder shipped in the public workspace.
  runtime_config=/etc/openclaw/runtime.json
else
  runtime_config="$runtime_root/config/runtime.json"
fi
if bash "$runtime_root/verification/validate-runtime-config.sh" "$runtime_config" >/dev/null 2>&1; then
  OPENCLAW_APPROVER_ID="$(jq -r '.approver' "$runtime_config")"
  OPENCLAW_WORKSPACE_ROOT="$(jq -r '.workspaceRoot' "$runtime_config")"
  OPENCLAW_CAPABILITY_ROOT="$(jq -r '.capabilityRoot' "$runtime_config")"
  OPENCLAW_BROKER_SOCKET="$(jq -r '.brokerSocket' "$runtime_config")"
else
  # Lobster command steps may run with a sanitized environment and the
  # runtime.json file can be stale after a config-only refresh. Recover only
  # the non-secret approver identity from the installed Gateway config; all
  # other paths remain fixed to the privileged service boundary.
  gateway_config="${OPENCLAW_CONFIG_PATH:-/etc/openclaw/openclaw.json}"
  OPENCLAW_APPROVER_ID="$(jq -r '.channels.discord.execApprovals.approvers[0] // empty' "$gateway_config" 2>/dev/null || true)"
  [[ "$OPENCLAW_APPROVER_ID" =~ ^[0-9]+$ ]] || {
    printf '%s\n' 'RUNTIME_CONFIG_BLOCKED: valid privileged runtime config or Discord approver is required' >&2
    exit 2
  }
  OPENCLAW_APPROVER_ID="discord:$OPENCLAW_APPROVER_ID"
  OPENCLAW_WORKSPACE_ROOT=/opt/openclaw-workspace
  OPENCLAW_CAPABILITY_ROOT=/var/lib/openclaw-broker/capabilities
  OPENCLAW_BROKER_SOCKET=/run/openclaw-broker/broker.sock
fi
export OPENCLAW_APPROVER_ID OPENCLAW_WORKSPACE_ROOT OPENCLAW_CAPABILITY_ROOT OPENCLAW_BROKER_SOCKET
