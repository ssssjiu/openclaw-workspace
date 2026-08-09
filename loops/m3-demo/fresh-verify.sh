#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 1 ]]; then printf 'usage: %s <run-directory>\n' "$0" >&2; exit 2; fi
run_dir="$1"
workspace_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$workspace_root/verification/openclaw-cli.sh"
verifier_workspace="${OPENCLAW_VERIFIER_WORKSPACE:-/home/ssssjiu/.openclaw/workspace-verifier}"
run_id="$(basename "$run_dir")"
raw="$run_dir/evaluator.raw.json"
result="$run_dir/evaluator-result.json"
[[ -d "$run_dir" ]] || { printf '%s\n' 'run directory missing' >&2; exit 2; }
mkdir -p "$verifier_workspace"

block() {
  local reason="$1"
  jq -n --arg reason "$reason" '{taskId:"m3-demo-controlled-mutation",status:"BLOCKED_EVALUATION",checks:[{criterion:"deterministic evidence contract",result:"fail",evidence:$reason}],requiredFixes:[$reason],summary:"Fresh verification refused to classify a contradictory or incomplete evidence packet."}' > "$result"
  printf '%s\n' "BLOCKED_EVALUATION: $reason" >&2
  exit 2
}

printf '%s\n' '# M3 Fresh Verification Packet' '' "- Run ID: $run_id" '- Objective: verify the approved workspace mutation and rollback evidence.' '' 'The evaluator is read-only. PASS requires target-content, apply, verification,' 'criteria, and snapshot evidence to agree; the worker claim is not trusted.' > "$verifier_workspace/VERIFICATION_PACKET.md"
cp "$run_dir"/preflight.json "$run_dir"/snapshot-target.txt "$run_dir"/apply.json "$run_dir"/verification.json "$run_dir"/target-content.txt "$verifier_workspace/"
cp "$run_dir"/identity.json "$verifier_workspace/"
cp "$workspace_root/loops/m3-demo/criteria.json" "$verifier_workspace/criteria.json"
criteria_sha="$(sha256sum "$workspace_root/loops/m3-demo/criteria.json" | awk '{print $1}')"
workflow_sha="$(sha256sum "$workspace_root/loops/m3-demo/m3-demo.lobster" | awk '{print $1}')"
implementation_hash="$(bash "$workspace_root/loops/m3-demo/implementation-hash.sh")" || block 'implementation manifest could not be calculated'
[[ -f "$run_dir/preflight.json" && -f "$run_dir/apply.json" && -f "$run_dir/verification.json" && -f "$run_dir/identity.json" ]] || block 'required run artifacts are missing'
expected_baseline="$(jq -r '.rollbackContent' "$verifier_workspace/criteria.json")"
snapshot_content="$(cat "$run_dir/snapshot-target.txt")"
target_content="$(cat "$run_dir/target-content.txt")"
[[ "$snapshot_content" == "$expected_baseline" ]] || block "snapshot is not declared baseline (expected $expected_baseline)"
[[ "$target_content" == "M3_APPLIED" ]] || block 'target does not contain the expected final content'
jq -e '.status == "APPLY_PASS" and .target == $target' --arg target "$workspace_root/loops/m3-demo/target.txt" "$run_dir/apply.json" >/dev/null || block 'apply artifact is not a PASS bound to the approved target'
jq -e '.status == "PASS" and .target == $target' --arg target "$workspace_root/loops/m3-demo/target.txt" "$run_dir/verification.json" >/dev/null || block 'deterministic verification artifact is not PASS'
jq -e --arg criteriaSha "$criteria_sha" --arg workflowSha "$workflow_sha" '.criteriaSha256 == $criteriaSha and .workflowSha256 == $workflowSha' "$run_dir/preflight.json" >/dev/null || block 'preflight artifact hashes do not match current criteria/workflow'
jq -e --arg implementationHash "$implementation_hash" '.implementationManifestSha256 == $implementationHash' "$run_dir/preflight.json" >/dev/null || block 'preflight implementation manifest does not match current adapter'
jq -e '.status == "IDENTITY_PASS" and .source == "gateway_verified"' "$run_dir/identity.json" >/dev/null || block 'approval identity artifact is not gateway verified'

manifest_files='[]'
for file in preflight.json snapshot-target.txt apply.json verification.json target-content.txt identity.json; do
  file_sha="$(sha256sum "$run_dir/$file" | awk '{print $1}')"
  manifest_files="$(jq --arg path "$file" --arg sha "$file_sha" '. + [{path:$path,sha256:$sha}]' <<<"$manifest_files")"
done
manifest_without_hash="$(jq -cS --argjson files "$manifest_files" '{schemaVersion:1,files:$files}' <<< '{}')"
manifest_sha="$(printf '%s' "$manifest_without_hash" | sha256sum | awk '{print $1}')"
jq -n --argjson files "$manifest_files" --arg packetSha "$manifest_sha" '{schemaVersion:1,files:$files,packetSha256:$packetSha}' > "$run_dir/evidence-manifest.json"

evidence="$(jq -cn --arg targetContent "$target_content" --arg snapshotContent "$snapshot_content" --slurpfile preflight "$run_dir/preflight.json" --slurpfile apply "$run_dir/apply.json" --slurpfile verification "$run_dir/verification.json" --slurpfile identity "$run_dir/identity.json" --slurpfile criteria "$verifier_workspace/criteria.json" '{targetContent:$targetContent,snapshotContent:$snapshotContent,preflight:$preflight[0],apply:$apply[0],verification:$verification[0],identity:$identity[0],criteria:$criteria[0]}')"
message="You are a fresh-context read-only verifier. Do not call tools. Return exactly one JSON object and no markdown or prose with taskId,status,checks,requiredFixes,summary. PASS only if targetContent is M3_APPLIED, snapshotContent is M3_BASELINE, apply.status is APPLY_PASS, verification.status is PASS, identity.status is IDENTITY_PASS, identity.source is gateway_verified, preflight.implementationManifestSha256 is $implementation_hash, and criteria names the same target. Evidence JSON follows: $evidence"
session_key="agent:evaluator:m3-demo-$run_id-final"
graph_id="m3-demo-evaluator-$run_id"
graph_status=BLOCKED
if ! bash "$workspace_root/loops/graph-registry.sh" acquire "$graph_id" "$run_id" "$session_key" "$session_key" 600 >/dev/null 2>&1; then
  block 'evaluator graph binding could not be acquired'
fi
cleanup_graph() {
  bash "$workspace_root/loops/graph-registry.sh" close "$graph_id" "$graph_status" >/dev/null 2>&1 || true
}
trap cleanup_graph EXIT
bash "$workspace_root/verification/require-agent-graph.sh" "$graph_id" "$session_key" || block 'evaluator graph binding is missing or invalid'
if ! openclaw_cli agent --agent evaluator --session-key "$session_key" --thinking off --message "$message" --json --timeout 180 > "$raw"; then
  block 'evaluator process failed'
fi
jq -e '.result.payloads[0].text' "$raw" >/dev/null 2>&1 || block 'evaluator response missing payload text'
jq -e '(.result.payloads // []) | all(.[]; (.type // "text") != "toolCall" and (.type // "text") != "tool_use")' "$raw" >/dev/null 2>&1 || block 'evaluator emitted a tool call'
jq -r '.result.payloads[0].text' "$raw" > "$result"
jq -e 'type == "object" and (.taskId|type=="string") and (.status|IN("PASS","NEEDS_WORK","BLOCKED_EVALUATION")) and (.checks|type=="array") and (.requiredFixes|type=="array") and (.summary|type=="string")' "$result" >/dev/null 2>&1 || block 'evaluator result contract invalid'
"$workspace_root/verification/evaluator-contract.sh" "$run_dir" "$result" "$run_dir/evidence-manifest.json" || exit $?
(cd "$run_dir" && sha256sum "$(basename "$result")" > "$(basename "$run_dir/evaluator-result.sha256")")
status="$(jq -r '.status' "$result")"
graph_status=COMPLETED
printf '%s\n' "taskId=m3-demo-controlled-mutation" "status=$status" "evaluatorResult=$result"
case "$status" in PASS) exit 0;; NEEDS_WORK) exit 1;; *) exit 2;; esac
