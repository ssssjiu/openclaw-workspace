#!/usr/bin/env bash
set -u -o pipefail

workspace="$(cd "$(dirname "$0")/.." && pwd)"
run_id="agent-graph-$(date -u +%Y%m%dT%H%M%SZ)"
graph_id="agent-orchestrator-smoke/$run_id"
run_dir="$workspace/verification/agent-graph-runs/$run_id"
log="$workspace/loops/run-log.jsonl"
mkdir -p "$run_dir"
registry="$workspace/loops/graph-registry.sh"
session_prefix="agent:research:$graph_id"
session_prefixes="$session_prefix,agent:evaluator:$graph_id"
owner_key="agent:main:main"
if ! bash "$registry" acquire "$graph_id" "$run_id" "$owner_key" "$session_prefixes" 900 >/dev/null; then
  printf '%s\n' 'AGENT_GRAPH_BLOCKED: unable to acquire durable graph registry binding' >&2
  exit 2
fi

emit() {
  jq -cn --arg event "$1" --arg node "$2" --arg role "$3" --arg graphId "$graph_id" --arg runId "$run_id" \
    '{event:$event,graphId:$graphId,runId:$runId,node:$node,role:$role,attempt:1,checkpoint:($runId+":"+$node),dependencies:[],externalEffects:false,runtimeSource:"agent_graph_runner",timestamp:(now|todateiso8601)}' >> "$log"
}
fail() { emit failed "$1" "$2"; bash "$registry" close "$graph_id" BLOCKED >/dev/null 2>&1 || true; jq -n --arg status BLOCKED_RUNTIME --arg reason "$3" --arg runId "$run_id" '{schemaVersion:1,status:$status,runId:$runId,reason:$reason,mutations:[],externalEffects:[]}' > "$run_dir/result.json"; cat "$run_dir/result.json"; exit 1; }

emit started orchestrator orchestrator
worker_prompt="$run_dir/worker-prompt.txt"
cat > "$worker_prompt" <<'EOF'
You are a bounded report-only Worker. Do not call tools, browse, edit files, send messages, or perform any external action. Return exactly one JSON object with taskId,status,summary,evidence. The smoke task is to report that the worker reached its checkpoint.
EOF
if ! openclaw agent --agent research --model qwen3-coder:30b --session-key "$session_prefix:worker" --message-file "$worker_prompt" --json --thinking off --timeout 120 > "$run_dir/worker.raw.json" 2> "$run_dir/worker.stderr"; then
  fail worker worker 'Worker agent invocation failed'
fi
[[ -s "$run_dir/worker.raw.json" ]] || fail worker worker 'Worker agent returned an empty result'
emit completed worker worker

verifier_prompt="$run_dir/verifier-prompt.txt"
worker_text="$(jq -r 'if (.result|type)=="object" then (.result.payloads[0].text // empty) elif (.result|type)=="string" then .result else empty end' "$run_dir/worker.raw.json" 2>/dev/null || true)"
[[ -n "$worker_text" ]] || fail verifier verifier 'Worker payload was missing'
worker_packet="$(jq -cS . <<<"$worker_text" 2>/dev/null || true)"
[[ -n "$worker_packet" ]] || fail verifier verifier 'Worker payload was not valid JSON'
jq -n --arg packet "$worker_packet" '"You are a fresh-context Verifier in a bounded smoke test. Do not call any tool, do not browse, do not access files or paths, do not edit anything, and do not send messages. The complete Worker packet is embedded below; do not try to read it from a file. Return exactly one JSON object with this schema: {taskId:string,status:\"PASS\",checks:[{criterion:string,result:\"pass\",evidence:string}],requiredFixes:[],summary:string}. Set status to PASS only when the embedded packet is valid JSON text and the check evidence explicitly identifies that embedded packet as the evidence. The checks field must contain objects, never strings. Embedded packet:\n---\n" + $packet + "\n---"' > "$verifier_prompt"
emit started verifier verifier
if ! openclaw agent --agent evaluator --model qwen3-coder:30b --session-key "agent:evaluator:$graph_id:verifier" --message-file "$verifier_prompt" --json --thinking off --timeout 120 > "$run_dir/verifier.raw.json" 2> "$run_dir/verifier.stderr"; then
  fail verifier verifier 'Verifier agent invocation failed'
fi
[[ -s "$run_dir/verifier.raw.json" ]] || fail verifier verifier 'Verifier agent returned an empty result'
verifier_text="$(jq -r 'if (.result|type)=="object" then (.result.payloads[0].text // empty) elif (.result|type)=="string" then .result else empty end' "$run_dir/verifier.raw.json" 2>/dev/null || true)"
[[ -n "$verifier_text" ]] || fail verifier verifier 'Verifier payload was missing'
verifier_packet="$(jq -cS . <<<"$verifier_text" 2>/dev/null || true)"
[[ -n "$verifier_packet" ]] || fail verifier verifier 'Verifier payload was not valid JSON'
jq -e 'type == "object" and (.taskId|type == "string") and .status == "PASS" and (.checks|type == "array" and length > 0) and all(.checks[]; .result == "pass" and (.evidence|type == "string" and length > 0)) and ((.requiredFixes // [])|length == 0) and (.summary|type == "string")' <<<"$verifier_packet" >/dev/null || fail verifier verifier 'Verifier did not return an evidence-backed PASS contract'
emit passed verifier verifier
jq -n --arg status PASS --arg runId "$run_id" --arg graphId "$graph_id" --arg worker "$run_dir/worker.raw.json" --arg verifier "$run_dir/verifier.raw.json" \
  '{schemaVersion:1,status:$status,runId:$runId,graphId:$graphId,workerEvidence:$worker,verifierEvidence:$verifier,mutations:[],externalEffects:[]}' > "$run_dir/result.json"
bash "$registry" close "$graph_id" COMPLETED >/dev/null
cat "$run_dir/result.json"
