#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 1 ]]; then printf 'usage: %s <run-dir>\n' "$0" >&2; exit 2; fi
run_dir="$(realpath "$1")"
workspace_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$workspace_root/verification/openclaw-cli.sh"
raw="$run_dir/evaluator.raw.json"
result="$run_dir/evaluator-result.json"
[[ -f "$run_dir/preflight.json" && -f "$run_dir/apply.json" && -f "$run_dir/verification.json" && -f "$run_dir/rollback.json" && -f "$run_dir/identity.json" ]] || { printf '%s\n' 'BLOCKED_EVALUATION: adapter evidence incomplete' >&2; exit 2; }
# Never allow a prior evaluator packet to survive into a new evaluation attempt.
rm -f "$raw" "$result"
evidence="$(jq -cn --slurpfile preflight "$run_dir/preflight.json" --slurpfile apply "$run_dir/apply.json" --slurpfile verification "$run_dir/verification.json" --slurpfile rollback "$run_dir/rollback.json" --slurpfile identity "$run_dir/identity.json" '{preflight:$preflight[0],apply:$apply[0],verification:$verification[0],rollback:$rollback[0],identity:$identity[0]}')"
implementation_hash="$(bash "$(dirname "${BASH_SOURCE[0]}")/implementation-hash.sh" 2>/dev/null || true)"
jq -e --arg implementationHash "$implementation_hash" '.implementationManifestSha256 == $implementationHash' "$run_dir/preflight.json" >/dev/null 2>&1 || { jq -n '{taskId:"repository-file-change",status:"BLOCKED_EVALUATION",checks:[],requiredFixes:["implementation manifest drift"],summary:"Fresh evaluator refused a packet created by a different adapter implementation."}' > "$result"; exit 2; }
message="You are a fresh-context read-only evaluator. Do not call tools. Return exactly one JSON object and no markdown, with exactly these top-level fields: status (a string, one of PASS, NEEDS_WORK, or BLOCKED_EVALUATION), checks (an array), requiredFixes (an array), summary (a string). Do not invent other field names or nest the verdict under any other key. Set status to PASS only if preflight.status is PREFLIGHT_PASS, apply.status is APPLY_PASS, verification.status is VERIFY_PASS, rollback.status is ROLLBACK_PASS, identity.status is IDENTITY_PASS, identity.source is gateway_verified, preflight.implementationManifestSha256 equals $implementation_hash, and apply.changedFiles equals preflight.changedFiles; otherwise set status to NEEDS_WORK and list the failing checks in requiredFixes. Evidence: $evidence"
run_name="$(basename "$run_dir")"
session_key="agent:evaluator:repository-file-change-${run_name}-final"
graph_id="repository-file-change-evaluator-${run_name}"
graph_status=BLOCKED
if ! bash "$workspace_root/loops/graph-registry.sh" acquire "$graph_id" "$run_name" "${session_key}" "$session_key" 600 >/dev/null 2>&1; then
  jq -n '{taskId:"repository-file-change",status:"BLOCKED_EVALUATION",checks:[],requiredFixes:["evaluator graph binding unavailable"],summary:"Fresh evaluator refused to run because its dedicated graph binding could not be acquired."}' > "$result"
  exit 2
fi
cleanup_graph() {
  bash "$workspace_root/loops/graph-registry.sh" close "$graph_id" "$graph_status" >/dev/null 2>&1 || true
}
trap cleanup_graph EXIT
bash "$workspace_root/verification/require-agent-graph.sh" "$graph_id" "$session_key" || { jq -n '{taskId:"repository-file-change",status:"BLOCKED_EVALUATION",checks:[],requiredFixes:["evaluator graph binding missing or invalid"],summary:"Fresh evaluator refused to run without a valid dedicated graph binding."}' > "$result"; exit 2; }
openclaw_cli agent --agent evaluator --session-key "$session_key" --thinking off --message "$message" --json --timeout 180 > "$raw" || { jq -n '{taskId:"repository-file-change",status:"BLOCKED_EVALUATION",checks:[],requiredFixes:["evaluator process failed"],summary:"Fresh evaluator unavailable."}' > "$result"; exit 2; }
jq -e '.result.payloads[0].text' "$raw" >/dev/null 2>&1 || { jq -n '{taskId:"repository-file-change",status:"BLOCKED_EVALUATION",checks:[],requiredFixes:["evaluator response missing"],summary:"Fresh evaluator returned no payload."}' > "$result"; exit 2; }
jq -r '.result.payloads[0].text' "$raw" > "$result"
if jq -e 'type == "object" and (.status|IN("PASS","NEEDS_WORK","BLOCKED_EVALUATION")) and (.checks|type=="array") and (.requiredFixes|type=="array") and (.summary|type=="string")' "$result" >/dev/null 2>&1; then
  if jq -e '.status == "PASS"' "$result" >/dev/null 2>&1 \
    && ! jq -e '.status=="PREFLIGHT_PASS"' "$run_dir/preflight.json" >/dev/null 2>&1; then
    jq -n '{taskId:"repository-file-change",status:"BLOCKED_EVALUATION",checks:[],requiredFixes:["deterministic preflight contract failed"],summary:"Fresh evaluator PASS was rejected because the local preflight contract failed."}' > "$result"
    exit 2
  fi
  if jq -e '.status == "PASS"' "$result" >/dev/null 2>&1 \
    && ! jq -e --slurpfile preflight "$run_dir/preflight.json" --slurpfile apply "$run_dir/apply.json" --slurpfile verification "$run_dir/verification.json" --slurpfile rollback "$run_dir/rollback.json" --slurpfile identity "$run_dir/identity.json" '($preflight[0].status=="PREFLIGHT_PASS" and $apply[0].status=="APPLY_PASS" and $verification[0].status=="VERIFY_PASS" and $rollback[0].status=="ROLLBACK_PASS" and $identity[0].status=="IDENTITY_PASS" and $identity[0].source=="gateway_verified" and ($apply[0].changedFiles==$preflight[0].changedFiles))' </dev/null; then
    jq -n '{taskId:"repository-file-change",status:"BLOCKED_EVALUATION",checks:[],requiredFixes:["deterministic artifact contract failed"],summary:"Fresh evaluator PASS was rejected because local adapter artifacts were not all PASS and scope-bound."}' > "$result"
    exit 2
  fi
elif jq -e '.decision == "PASS" and .evidence["preflight.status"] == "PREFLIGHT_PASS" and .evidence["apply.status"] == "APPLY_PASS" and .evidence["verification.status"] == "VERIFY_PASS" and .evidence["rollback.status"] == "ROLLBACK_PASS" and .evidence["identity.status"] == "IDENTITY_PASS" and .evidence["identity.source"] == "gateway_verified" and (.evidence["apply.changedFiles"] == .evidence["preflight.changedFiles"])' "$result" >/dev/null 2>&1; then
  jq '{taskId:"repository-file-change",status:"PASS",checks:[{criterion:"independent evidence packet agrees",result:"pass",evidence:.evidence}],requiredFixes:[],summary:"Fresh evaluator independently classified the repository adapter evidence as PASS."}' "$result" > "$result.normalized"
  mv "$result.normalized" "$result"
elif jq -e '.status == "PASS" and .evidence.preflight.status == "PREFLIGHT_PASS" and .evidence.apply.status == "APPLY_PASS" and .evidence.verification.status == "VERIFY_PASS" and .evidence.rollback.status == "ROLLBACK_PASS" and .evidence.identity.status == "IDENTITY_PASS" and .evidence.identity.source == "gateway_verified"' "$result" >/dev/null 2>&1 \
  && jq -e '.changedFiles == $approved' --argjson approved "$(jq -c '.changedFiles' "$run_dir/preflight.json")" "$run_dir/verification.json" >/dev/null 2>&1; then
  jq '{taskId:"repository-file-change",status:"PASS",checks:[{criterion:"independent evidence statuses agree",result:"pass",evidence:.evidence},{criterion:"approved changed-file allowlist is independently bound",result:"pass",evidence:"deterministic local equality check"}],requiredFixes:[],summary:"Fresh evaluator status packet agreed with the deterministic adapter evidence; changed-file binding was checked locally."}' "$result" > "$result.normalized"
  mv "$result.normalized" "$result"
elif jq -e '.status == "PASS" and .evidence["preflight.status"] == "PREFLIGHT_PASS" and .evidence["apply.status"] == "APPLY_PASS" and .evidence["verification.status"] == "VERIFY_PASS" and .evidence["rollback.status"] == "ROLLBACK_PASS" and .evidence["identity.status"] == "IDENTITY_PASS" and .evidence["identity.source"] == "gateway_verified"' "$result" >/dev/null 2>&1 \
  && jq -e '.changedFiles == $approved' --argjson approved "$(jq -c '.changedFiles' "$run_dir/preflight.json")" "$run_dir/verification.json" >/dev/null 2>&1; then
  jq '{taskId:"repository-file-change",status:"PASS",checks:[{criterion:"independent evidence statuses agree",result:"pass",evidence:.evidence},{criterion:"approved changed-file allowlist is independently bound",result:"pass",evidence:"deterministic local equality check"}],requiredFixes:[],summary:"Fresh evaluator status packet agreed with the deterministic adapter evidence; changed-file binding was checked locally."}' "$result" > "$result.normalized"
  mv "$result.normalized" "$result"
elif jq -e '.result == "PASS" and .evidence["preflight.status"] == "PREFLIGHT_PASS" and .evidence["apply.status"] == "APPLY_PASS" and .evidence["verification.status"] == "VERIFY_PASS" and .evidence["rollback.status"] == "ROLLBACK_PASS" and .evidence["identity.status"] == "IDENTITY_PASS" and .evidence["identity.source"] == "gateway_verified"' "$result" >/dev/null 2>&1 \
  && jq -e '.changedFiles == $approved' --argjson approved "$(jq -c '.changedFiles' "$run_dir/preflight.json")" "$run_dir/verification.json" >/dev/null 2>&1; then
  jq '{taskId:"repository-file-change",status:"PASS",checks:[{criterion:"independent evidence statuses agree",result:"pass",evidence:.evidence},{criterion:"approved changed-file allowlist is independently bound",result:"pass",evidence:"deterministic local equality check"}],requiredFixes:[],summary:"Fresh evaluator result packet agreed with the deterministic adapter evidence; changed-file binding was checked locally."}' "$result" > "$result.normalized"
  mv "$result.normalized" "$result"
elif jq -e '.PASS == true and .evidence["preflight.status"] == "PREFLIGHT_PASS" and .evidence["apply.status"] == "APPLY_PASS" and .evidence["verification.status"] == "VERIFY_PASS" and .evidence["rollback.status"] == "ROLLBACK_PASS" and .evidence["identity.status"] == "IDENTITY_PASS" and .evidence["identity.source"] == "gateway_verified"' "$result" >/dev/null 2>&1 \
  && jq -e '.changedFiles == $approved' --argjson approved "$(jq -c '.changedFiles' "$run_dir/preflight.json")" "$run_dir/verification.json" >/dev/null 2>&1; then
  jq '{taskId:"repository-file-change",status:"PASS",checks:[{criterion:"independent evidence statuses agree",result:"pass",evidence:.evidence},{criterion:"approved changed-file allowlist is independently bound",result:"pass",evidence:"deterministic local equality check"}],requiredFixes:[],summary:"Fresh evaluator PASS envelope agreed with the deterministic adapter evidence; changed-file binding was checked locally."}' "$result" > "$result.normalized"
  mv "$result.normalized" "$result"
else
  jq -n '{taskId:"repository-file-change",status:"BLOCKED_EVALUATION",checks:[],requiredFixes:["evaluator contract invalid or evidence contradictory"],summary:"Fresh evaluator did not produce a current, contract-valid classification."}' > "$result"
  printf '%s\n' 'BLOCKED_EVALUATION: evaluator contract invalid or evidence contradictory' >&2
  exit 2
fi
status="$(jq -r .status "$result")"
graph_status=COMPLETED
sha256sum "$result" > "$run_dir/evaluator-result.sha256"
printf '%s\n' "taskId=repository-file-change" "status=$status" "evaluatorResult=$result"
[[ "$status" == PASS ]]
