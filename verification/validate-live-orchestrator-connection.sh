#!/usr/bin/env bash
set -u -o pipefail

log="${1:-$(dirname "$0")/../loops/run-log.jsonl}"
out="${2:-}"
[[ -f "$log" ]] || { printf 'ORCHESTRATOR_CONNECTION_BLOCKED: live run log missing\n' >&2; exit 2; }
fail() {
  local message="$1"
  local report
  report="$(jq -cn --arg status "BLOCKED_CONNECTION" --arg reason "$message" --arg log "$log" '{schemaVersion:1,mode:"read-only",status:$status,reason:$reason,source:$log,graphEvents:0,mutations:[],externalEffects:[]}')"
  if [[ -n "$out" ]]; then printf '%s\n' "$report" > "$out"; else printf '%s\n' "$report"; fi
  return 1
}

total="$(jq -s 'length' "$log")" || { fail 'run log is not valid JSONL'; exit 1; }
graph_events="$(jq -s '[.[] | select((.graphId|type)=="string" and (.node|type)=="string" and (.role|type)=="string" and (.checkpoint|type)=="string" and (.externalEffects==false))] | length' "$log")"
if [[ "$graph_events" -eq 0 ]]; then
  fail "no graph events found in $total valid run-log records; scheduler event bridge is not connected"
  exit 1
fi
report="$(jq -cn --arg status PASS --arg log "$log" --argjson total "$total" --argjson graphEvents "$graph_events" '{schemaVersion:1,mode:"read-only",status:$status,source:$log,totalRecords:$total,graphEvents:$graphEvents,mutations:[],externalEffects:[]}')"
if [[ -n "$out" ]]; then printf '%s\n' "$report" > "$out"; else printf '%s\n' "$report"; fi
