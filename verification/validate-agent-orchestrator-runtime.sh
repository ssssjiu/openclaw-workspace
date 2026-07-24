#!/usr/bin/env bash
set -u -o pipefail

log="${1:-$(dirname "$0")/../loops/run-log.jsonl}"
[[ -f "$log" ]] || { printf 'AGENT_ORCHESTRATOR_BLOCKED: live run log missing\n' >&2; exit 2; }
[[ -s "$log" ]] || { printf 'AGENT_ORCHESTRATOR_BLOCKED: live run log empty\n' >&2; exit 2; }
report() {
  jq -cn --arg status "$1" --arg reason "$2" --arg log "$log" --argjson graphCount "${3:-0}" \
    '{schemaVersion:1,mode:"read-only",status:$status,reason:$reason,source:$log,qualifiedGraphs:$graphCount,mutations:[],externalEffects:[]}'
}
qualified="$(jq -s '
  map(select((.runtimeSource // "") == "agent_graph_runner")) |
  if length == 0 then error("no agent graph events")
  elif any(.[]; (type != "object" or (.graphId|type) != "string" or (.runId|type) != "string" or (.node|type) != "string" or (.role|type) != "string" or (.event|type) != "string" or (.externalEffects // false) != false))
  then error("invalid or unsafe agent graph event")
  else
    [group_by(.graphId)[] | select(length > 0) |
      {graphId:.[0].graphId,
       runIds:(map(.runId)|unique),
       roles:(map(.role)|unique),
       nodes:(map(.node)|unique),
       checkpoints:(map(.checkpoint)|unique),
       events:(map(.event)),
       ordered:sort_by(.timestamp)} |
      select((.runIds|length) == 1 and (.checkpoints|length) == (.nodes|length) and
             (.roles|index("orchestrator")) != null and
             (.roles|index("worker")) != null and
             (.roles|index("verifier")) != null and
             ((.ordered | map(select(.role == "orchestrator" and .event == "started")) | length) == 1) and
             ((.ordered | map(select(.role == "worker" and .event == "completed")) | length) >= 1) and
             ((.ordered | map(select(.role == "verifier" and .event == "started")) | length) == 1) and
             ((.ordered | map(select(.role == "verifier" and .event == "passed")) | length) == 1) and
             ((.ordered | map(.role + ":" + .event) | join(",")) | test("orchestrator:started.*worker:completed.*verifier:started.*verifier:passed")))] | length
  end
' "$log")" || { report BLOCKED_RUNTIME 'invalid, unsafe, or malformed agent graph event' 0; exit 2; }
if [[ "$qualified" -eq 0 ]]; then
  report BLOCKED_RUNTIME 'no graph contains orchestrator, worker, and verifier events from one runtime' 0
  exit 1
fi
report PASS 'qualified runtime graph found' "$qualified"
