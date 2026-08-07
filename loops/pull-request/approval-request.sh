#!/usr/bin/env bash
set -u -o pipefail
packet="$(cat)"
base="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
run_dir="$base/runs/current"
target_hash="$(printf '%s' "$packet" | jq -cS . | sha256sum | awk '{print $1}')"
criteria_hash="$(sha256sum "$base/criteria.json" | awk '{print $1}')"
workflow_hash="$(sha256sum "$base/pull-request.lobster" | awk '{print $1}')"
flow_id="pull-request-$(date -u +%Y%m%dT%H%M%SZ)"
approver="$(jq -r .requiredApprover "$base/criteria.json")"
jq -n \
  --arg operation "pull-request" \
  --arg runDir "$run_dir" \
  --arg flowId "$flow_id" \
  --arg approver "$approver" \
  --arg targetHash "$target_hash" \
  --arg criteriaHash "$criteria_hash" \
  --arg workflowHash "$workflow_hash" \
  --arg evidenceHash "$target_hash" \
  '[{__openclawCapabilityRequest:{operation:$operation,runDir:$runDir,flowId:$flowId,approver:$approver,targetHash:$targetHash,criteriaHash:$criteriaHash,workflowHash:$workflowHash,evidenceHash:$evidenceHash,revision:0}}]'
