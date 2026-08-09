#!/usr/bin/env bash
set -u -o pipefail
[[ $# -eq 1 ]] || { printf 'usage: %s <run-dir>\n' "$0" >&2; exit 2; }
run_dir="$(realpath "$1")"
workspace_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$workspace_root/verification/openclaw-cli.sh"
result="$run_dir/evaluator-result.json"
raw="$run_dir/evaluator.raw.json"
for file in preflight.json identity.json canary.json push.json verification.json; do
  [[ -f "$run_dir/$file" ]] || { jq -n --arg reason "missing $file" '{taskId:"git-push",status:"BLOCKED_EVALUATION",checks:[],requiredFixes:[$reason],summary:"Fresh evaluator refused incomplete push evidence."}' > "$result"; exit 2; }
done
remote_commit="$(jq -r '.remoteCommit // empty' "$run_dir/verification.json")"
approved_commit="$(jq -r '.commit // empty' "$run_dir/preflight.json")"
message="You are a fresh-context read-only evaluator. Do not call tools. Return exactly one JSON object and no markdown, with exactly these top-level fields: taskId (the string \"git-push\"), status (a string, one of PASS, NEEDS_WORK, or BLOCKED_EVALUATION), checks (an array), requiredFixes (an array), summary (a string). Do not invent other field names or nest the verdict under any other key. Set status to PASS only if preflight.status is PREFLIGHT_PASS, identity.status is IDENTITY_PASS and identity.source is gateway_verified, canary.status is CANARY_PASS, push.status is PUSH_PASS, verification.status is VERIFY_PASS, and verification.remoteCommit equals preflight.commit; otherwise set status to NEEDS_WORK and list the failing checks in requiredFixes. Evidence: $(jq -cn --slurpfile preflight "$run_dir/preflight.json" --slurpfile identity "$run_dir/identity.json" --slurpfile canary "$run_dir/canary.json" --slurpfile push "$run_dir/push.json" --slurpfile verification "$run_dir/verification.json" '{preflight:$preflight[0],identity:$identity[0],canary:$canary[0],push:$push[0],verification:$verification[0]}')"
session_key="agent:evaluator:git-push-$(basename "$run_dir")-final"
graph_id="git-push-evaluator-$(basename "$run_dir")"
graph_status=BLOCKED
bash "$workspace_root/loops/graph-registry.sh" acquire "$graph_id" "$(basename "$run_dir")" "$session_key" "$session_key" 600 >/dev/null 2>&1 || { jq -n '{taskId:"git-push",status:"BLOCKED_EVALUATION",checks:[],requiredFixes:["evaluator graph binding unavailable"],summary:"Fresh evaluator graph binding could not be acquired."}' > "$result"; exit 2; }
cleanup_graph() { bash "$workspace_root/loops/graph-registry.sh" close "$graph_id" "$graph_status" >/dev/null 2>&1 || true; }
trap cleanup_graph EXIT
bash "$workspace_root/verification/require-agent-graph.sh" "$graph_id" "$session_key" || { jq -n '{taskId:"git-push",status:"BLOCKED_EVALUATION",checks:[],requiredFixes:["evaluator graph binding invalid"],summary:"Fresh evaluator graph binding was rejected."}' > "$result"; exit 2; }
openclaw_cli agent --agent evaluator --session-key "$session_key" --thinking off --message "$message" --json --timeout 180 > "$raw" || { jq -n '{taskId:"git-push",status:"BLOCKED_EVALUATION",checks:[],requiredFixes:["evaluator process failed"],summary:"Fresh evaluator unavailable."}' > "$result"; exit 2; }
jq -e '.result.payloads[0].text' "$raw" >/dev/null 2>&1 || { jq -n '{taskId:"git-push",status:"BLOCKED_EVALUATION",checks:[],requiredFixes:["evaluator response missing"],summary:"Fresh evaluator returned no payload."}' > "$result"; exit 2; }
jq -r '.result.payloads[0].text' "$raw" > "$result"
jq -e 'type=="object" and (.taskId|type=="string") and (.status|IN("PASS","NEEDS_WORK","BLOCKED_EVALUATION")) and (.checks|type=="array") and (.requiredFixes|type=="array") and (.summary|type=="string")' "$result" >/dev/null 2>&1 || { jq -n '{taskId:"git-push",status:"BLOCKED_EVALUATION",checks:[],requiredFixes:["evaluator contract invalid"],summary:"Fresh evaluator contract was invalid."}' > "$result"; exit 2; }
jq '.taskId="git-push"' "$result" > "$result.normalized" && mv "$result.normalized" "$result"
if [[ "$(jq -r .status "$result")" == PASS ]] && [[ "$remote_commit" != "$approved_commit" ]]; then jq -n '{taskId:"git-push",status:"BLOCKED_EVALUATION",checks:[],requiredFixes:["remote commit mismatch"],summary:"Fresh evaluator PASS was rejected by deterministic remote binding."}' > "$result"; exit 2; fi
graph_status=COMPLETED
sha256sum "$result" > "$run_dir/evaluator-result.sha256"
[[ "$(jq -r .status "$result")" == PASS ]]
