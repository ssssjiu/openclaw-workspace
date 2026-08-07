#!/usr/bin/env bash
set -u -o pipefail
packet="$(cat)"
run_dir="$(jq -r '.runDir // empty' <<<"$packet")"
target="$(jq -r '.target // empty' <<<"$packet")"
criteria="$(jq -r '.criteria // empty' <<<"$packet")"
workspace_root="${OPENCLAW_WORKSPACE_ROOT:-/opt/openclaw-workspace}"
result="$run_dir/evaluator-result.json"
if [[ -z "$target" && -f "$run_dir/preflight.json" ]]; then
  target="$(jq -r '.target // empty' "$run_dir/preflight.json")"
fi
diagnostic="${OPENCLAW_FRESH_VERIFY_DIAGNOSTIC_FILE:-/var/lib/openclaw-gateway/live-approval-fresh-verify.last.json}"
write_diagnostic() {
  jq -n \
    --arg runDir "$run_dir" \
    --arg target "$target" \
    --arg criteria "$criteria" \
    --arg flowId "$flow_id" \
    --arg contract "$workspace_root/contracts/validate-approval-identity.sh" \
    --argjson preflight "$(test -f "$run_dir/preflight.json" && echo true || echo false)" \
    --argjson identity "$(test -f "$run_dir/identity.json" && echo true || echo false)" \
    --argjson apply "$(test -f "$run_dir/apply.json" && echo true || echo false)" \
    --argjson delivery "$(test -f "$run_dir/delivery.json" && echo true || echo false)" \
    --argjson verification "$(test -f "$run_dir/verification.json" && echo true || echo false)" \
    --argjson contractExists "$(test -f "$workspace_root/contracts/validate-approval-identity.sh" && echo true || echo false)" \
    '{runDir:$runDir,target:$target,criteria:$criteria,flowId:$flowId,artifacts:{preflight:$preflight,identity:$identity,apply:$apply,delivery:$delivery,verification:$verification},contract:{path:$contract,exists:$contractExists}}' \
    > "$diagnostic" 2>/dev/null || true
}
flow_id=""
[[ -n "$run_dir" && -f "$run_dir/preflight.json" && -f "$run_dir/identity.json" && -f "$run_dir/apply.json" && -f "$run_dir/delivery.json" && -f "$run_dir/verification.json" ]] || {
  write_diagnostic
  jq -n --arg runDir "$run_dir" --arg target "$target" '{status:"BLOCKED_EVALUATION",runDir:$runDir,target:$target,checks:[],requiredFixes:["live approval evidence incomplete"],summary:"Fresh verifier refused incomplete live approval evidence."}' > "$result"
  exit 2
}
criteria="$run_dir/criteria.json"; flow_id="$(jq -r '.flowId' "$run_dir/preflight.json")"
evidence_ok=0
if jq -n -e --slurpfile preflight "$run_dir/preflight.json" --slurpfile identity "$run_dir/identity.json" --slurpfile apply "$run_dir/apply.json" --slurpfile delivery "$run_dir/delivery.json" --slurpfile verification "$run_dir/verification.json" '($preflight[0].status=="PREFLIGHT_PASS" and $identity[0].status=="IDENTITY_PASS" and $identity[0].source=="gateway_verified" and $apply[0].status=="APPLY_PASS" and $apply[0].mutationCount==1 and $delivery[0].status=="PASS" and ($delivery[0].messageIds|type)=="array" and ($delivery[0].messageIds|length)>0 and $verification[0].status=="VERIFY_PASS" and $verification[0].mutationCount==1)' >/dev/null 2>&1 && bash "$workspace_root/contracts/validate-approval-identity.sh" "$run_dir/identity.json" "$criteria" "$flow_id" >/dev/null 2>&1; then
  evidence_ok=1
fi
if (( evidence_ok == 1 )); then
  jq -n --arg runDir "$run_dir" --arg target "$target" '{status:"PASS",runDir:$runDir,target:$target,checks:[{criterion:"fresh verifier independently matched approval, mutation, and post-check evidence",result:"pass",evidence:"temporary live approval artifacts"}],requiredFixes:[],summary:"Fresh verifier accepted the temporary live approval evidence."}' > "$result"
else
  write_diagnostic
  jq -n --arg runDir "$run_dir" --arg target "$target" '{status:"BLOCKED_EVALUATION",runDir:$runDir,target:$target,checks:[],requiredFixes:["live approval evidence contradictory"],summary:"Fresh verifier rejected the temporary live approval evidence."}' > "$result"
  exit 2
fi
sha256sum "$result" > "$run_dir/evaluator-result.sha256"
cat "$result"
