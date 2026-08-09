#!/usr/bin/env bash
set -u -o pipefail

# Off-hours batch runner for the escalation queue (see
# verification/run-escalation-batch.sh + config/agent-routing.json's
# escalation block: deepseek-r1:32b is too slow for interactive turns,
# so evaluator disagreements get queued and drained here instead.
#
# Points at the CANDIDATE gateway/state, not production — this whole
# role->model routing design is still candidate-only (see Track C).
# Update OPENCLAW_STATE_DIR/OPENCLAW_CONFIG_PATH here when promoted.

workspace_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
candidate_state="/home/ssssjiu/.openclaw-candidate-state"
log_dir="$candidate_state/logs"
mkdir -p "$log_dir"

set -a
source "$candidate_state/candidate.env"
set +a
export OPENCLAW_GATEWAY_TOKEN="$(jq -r .gateway_token /home/ssssjiu/.config/openclaw/gateway-secrets.json)"

{
  printf '\n=== %s ===\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  bash "$workspace_dir/verification/run-escalation-batch.sh"
} >> "$log_dir/escalation-batch.log" 2>&1
