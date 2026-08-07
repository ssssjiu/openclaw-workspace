#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
runtime_config="${OPENCLAW_RUNTIME_CONFIG:-/etc/openclaw/runtime.json}"
source "$root/verification/runtime-config.sh" || exit $?
workspace_root="${OPENCLAW_WORKSPACE_ROOT:-$root}"
packet="$(cat)"
run_dir="$(jq -r '.runDir' <<<"$packet")"
criteria="$(jq -r '.criteria' <<<"$packet")"
target="$(jq -r '.target' <<<"$packet")"
capability="${OPENCLAW_APPROVAL_CAPABILITY_FILE:-}"
[[ -n "$capability" && -f "$capability" ]] || { printf '%s\n' 'LIVE_APPROVAL_BLOCKED: capability missing' >&2; exit 2; }
approver="$(jq -r '.approver' "$capability")"
approval_id="$(jq -r '.approvalId' "$capability")"
flow_id="$(jq -r '.flowId' "$capability")"
evidence_dir="${OPENCLAW_APPROVAL_EVIDENCE_DIR:-/var/lib/openclaw-gateway/approval-evidence}"
delivery_file=""
while IFS= read -r candidate; do
  [[ -n "$candidate" ]] || continue
  if jq -e --arg approvalId "$approval_id" '.approvalId==$approvalId' "$candidate" >/dev/null 2>&1 && bash "$root/verification/validate-approval-delivery-evidence.sh" "$candidate" >/dev/null 2>&1; then
    delivery_file="$candidate"
    break
  fi
done < <(find "$evidence_dir" -maxdepth 1 -type f -name '*.json' -print 2>/dev/null | sort)
[[ -n "$delivery_file" ]] || {
  printf '%s\n' 'LIVE_APPROVAL_BLOCKED: Discord delivery evidence missing' >&2
  exit 2
}
jq '.' "$delivery_file" > "$run_dir/delivery.json"
payload="$(jq -nc --arg flowId "$flow_id" --arg approvalId "$approval_id" --arg subject "$approver" '{source:"gateway_verified",subject:$subject,flowId:$flowId,approvalId:$approvalId}')"
payload_hash="$(printf '%s' "$payload" | sha256sum | awk '{print $1}')"
jq -n --arg approver "$approver" --arg approvalId "$approval_id" --arg flowId "$flow_id" --arg payload "$payload" --arg payloadHash "$payload_hash" '{schemaVersion:1,status:"IDENTITY_PASS",source:"gateway_verified",subject:$approver,approvalId:$approvalId,flowId:$flowId,assertionPayload:$payload,assertionSha256:$payloadHash}' > "$run_dir/identity.json"
OPENCLAW_RUNTIME_CONFIG="$runtime_config" OPENCLAW_TEST_MODE=1 \
  bash "$workspace_root/verification/mutation-gate.sh" "$run_dir" "$criteria" workflow-run >/dev/null || exit $?
# A live approval is one-shot. Consume the Gateway-issued capability only
# after all packet/hash checks pass and immediately before the mutation.
python3 "$root/verification/consume-approval-capability.py" "$OPENCLAW_BROKER_SOCKET" "$(basename "$capability")" workflow-run "$run_dir" >/dev/null || exit $?
printf '%s\n' LIVE_APPLIED > "$target"
jq -n --arg runDir "$run_dir" --arg target "$target" --slurpfile delivery "$run_dir/delivery.json" '{status:"APPLY_PASS",runDir:$runDir,target:$target,mutationCount:1,deliveryEvidence:$delivery[0],externalEffects:[]}' | tee "$run_dir/apply.json"
