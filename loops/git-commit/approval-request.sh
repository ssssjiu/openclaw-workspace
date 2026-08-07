#!/usr/bin/env bash
set -u -o pipefail
packet="$(cat)"
base="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
run_dir="$(printf '%s' "$packet" | jq -r .runDir)"
target_hash="$(printf '%s' "$packet" | jq -r .stagedDiffSha256)"
criteria_hash="$(sha256sum "$base/criteria.json" | awk '{print $1}')"
workflow_hash="$(sha256sum "$base/git-commit.lobster" | awk '{print $1}')"
evidence_hash="$(printf '%s' "$packet" | jq -cS 'del(.runDir)' | sha256sum | awk '{print $1}')"
flow_id="git-commit-$(basename "$run_dir")"
approver="$(jq -r .requiredApprover "$base/criteria.json")"
jq -n \
  --arg operation "git-commit" \
  --arg runDir "$run_dir" \
  --arg flowId "$flow_id" \
  --arg approver "$approver" \
  --arg targetHash "$target_hash" \
  --arg criteriaHash "$criteria_hash" \
  --arg workflowHash "$workflow_hash" \
  --arg evidenceHash "$evidence_hash" \
  '[{__openclawCapabilityRequest:{operation:$operation,runDir:$runDir,flowId:$flowId,approver:$approver,targetHash:$targetHash,criteriaHash:$criteriaHash,workflowHash:$workflowHash,evidenceHash:$evidenceHash,revision:0}}]'
