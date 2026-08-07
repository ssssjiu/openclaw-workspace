#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$root/verification/runtime-config.sh" || exit $?
tmp="$(mktemp -d /tmp/openclaw-live-approval-e2e.XXXXXX)"
# This directory must survive the preflight process so the approval, apply,
# verify, and rollback steps can share the same packet. The rollback step owns
# cleanup; a preflight failure leaves the fixture for explicit classification.
run_dir="$tmp/run"
target="$tmp/target.txt"
criteria="$run_dir/criteria.json"
mkdir -p "$run_dir"
printf '%s\n' BASELINE > "$target"
approver="${OPENCLAW_APPROVER_ID:?OPENCLAW_APPROVER_ID is required}"
if [[ "$approver" =~ ^discord:([0-9]+)$ ]]; then
  approver="discord:${BASH_REMATCH[1]}"
elif [[ "$approver" =~ ^[0-9]+$ ]]; then
  approver="discord:$approver"
else
  printf '%s\n' 'LIVE_APPROVAL_PREFLIGHT_BLOCKED: approver id invalid' >&2
  exit 2
fi
jq -n --arg approver "$approver" '{requiredApprover:$approver}' > "$criteria"
workflow_file="$root/verification/live-approval-e2e.lobster"
workflow_hash="$(sha256sum "$workflow_file" | awk "{print \$1}")"
jq -n --arg runDir "$run_dir" --arg flowId "live-approval-$(basename "$run_dir")" --arg target "$target" --arg criteria "$criteria" --arg workflowSha256 "$workflow_hash" --arg status PREFLIGHT_PASS --arg adapter workflow-run --arg beforeContent BASELINE --arg plannedContent LIVE_APPLIED "{status:\$status,adapter:\$adapter,runDir:\$runDir,flowId:\$flowId,target:\$target,criteria:\$criteria,workflowSha256:\$workflowSha256,beforeContent:\$beforeContent,plannedContent:\$plannedContent,sideEffects:[\"modify one temporary file only\"],forbiddenEffects:[\"workspace mutation\",\"commit\",\"push\",\"PR\",\"deployment\",\"deletion\",\"restart\",\"credential-change\"]}" > "$run_dir/preflight.base.json"
target_hash="$(bash "$root/verification/target-hash.sh" "$run_dir/preflight.base.json")"
jq --arg targetHash "$target_hash" '. + {targetHash:$targetHash}' "$run_dir/preflight.base.json" | tee "$run_dir/preflight.json"
