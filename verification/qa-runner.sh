#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 2 ]]; then
  printf '%s\n' 'usage: sudo bash verification/run-live-approval-e2e.sh <discord:approver-id> <user:discord-id>' >&2
  exit 2
fi

approver_id="$1"
reply_to="$2"
[[ "$approver_id" =~ ^discord:[0-9]+$ ]] || { printf '%s\n' 'QA_E2E_BLOCKED: approver must be discord:<numeric-id>' >&2; exit 2; }
[[ "$reply_to" =~ ^user:[0-9]+$ ]] || { printf '%s\n' 'QA_E2E_BLOCKED: reply target must be user:<numeric-id>' >&2; exit 2; }
[[ "$(id -u)" == 0 ]] || { printf '%s\n' 'QA_E2E_BLOCKED: run through sudo' >&2; exit 2; }

qa_root="${OPENCLAW_QA_ROOT:-/opt/openclaw-qa-live}"
config_path="${OPENCLAW_CONFIG_PATH:-/etc/openclaw/openclaw.json}"
state_dir="${OPENCLAW_STATE_DIR:-/var/lib/openclaw-gateway}"
runtime_config="${OPENCLAW_RUNTIME_CONFIG:-/etc/openclaw/runtime.json}"
broker_socket="${OPENCLAW_BROKER_SOCKET:-/run/openclaw-broker/broker.sock}"
evidence_dir="${OPENCLAW_APPROVAL_EVIDENCE_DIR:-/var/lib/openclaw-gateway/approval-evidence}"
workspace_root="${OPENCLAW_WORKSPACE_ROOT:-/opt/openclaw-workspace}"
runtime_entrypoint="${OPENCLAW_RUNTIME_ENTRYPOINT:-/opt/openclaw-runtime/openclaw/dist/index.js}"
pipeline="$qa_root/verification/live-approval-e2e.lobster"
[[ "$qa_root" == /* && "$qa_root" != / ]] || { printf '%s\n' 'QA_E2E_BLOCKED: QA root must be an absolute non-root path' >&2; exit 2; }
[[ -f "$pipeline" ]] || { printf 'QA_E2E_BLOCKED: QA workflow missing: %s\n' "$pipeline" >&2; exit 2; }

 gateway_token="$(jq -er '.gateway_token' /etc/openclaw/gateway-secrets.json)"
exec sudo -u openclaw-gateway env \
  HOME=/var/lib/openclaw-gateway \
  OPENCLAW_CONFIG_PATH="$config_path" \
  OPENCLAW_STATE_DIR="$state_dir" \
  OPENCLAW_WORKSPACE_ROOT="$workspace_root" \
  OPENCLAW_RUNTIME_CONFIG="$runtime_config" \
  OPENCLAW_BROKER_SOCKET="$broker_socket" \
  OPENCLAW_APPROVAL_EVIDENCE_DIR="$evidence_dir" \
  OPENCLAW_QA_ROOT="$qa_root" \
  OPENCLAW_APPROVER_ID="$approver_id" \
  OPENCLAW_GATEWAY_TOKEN="$gateway_token" \
  /usr/bin/node "$runtime_entrypoint" agent \
  --agent approval-runner \
  --session-key "live-approval-e2e-$(date +%s)" \
  --channel discord \
  --deliver \
  --reply-channel discord \
  --reply-to "$reply_to" \
  --message "Call lobster.run exactly once with action=\"run\", pipeline=\"$pipeline\", timeoutMs=120000. Do not use exec, read, or search. Wait for approval and report the exact result." \
  --json
