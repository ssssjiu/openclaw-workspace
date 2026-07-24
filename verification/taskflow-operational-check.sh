#!/usr/bin/env bash
set -u -o pipefail
out_dir="${1:-/tmp/openclaw-taskflow-operational-check}"
mkdir -p "$out_dir"
report="$out_dir/report.json"
status=PASS
checks='[]'
add_check() { checks="$(jq --arg id "$1" --arg result "$2" --arg evidence "$3" '. + [{checkId:$id,result:$result,evidence:$evidence}]' <<<"$checks")"; [[ "$2" == PASS ]] || status=BLOCKED; }
command -v openclaw >/dev/null 2>&1 || add_check cli BLOCKED 'openclaw executable missing'
if command -v openclaw >/dev/null 2>&1; then
  if openclaw tasks flow list --json > "$out_dir/flows.json" 2>"$out_dir/flows.err"; then add_check flow_inventory PASS 'read-only task flow inventory collected'; else add_check flow_inventory BLOCKED "task flow inventory failed; see $out_dir/flows.err"; fi
fi
[[ -f "$HOME/.openclaw/workspace/loops/CONTRACT.md" ]] && add_check state_contract PASS 'loops/CONTRACT.md exists' || add_check state_contract BLOCKED 'state contract missing'
[[ -f "$HOME/.openclaw/workspace/loops/run-log.jsonl" ]] && add_check event_log PASS 'run-log.jsonl exists' || add_check event_log BLOCKED 'event log missing'
[[ ! -e "$HOME/.openclaw/workspace/loops/STOP" ]] && add_check kill_switch PASS 'STOP is not active' || add_check kill_switch BLOCKED 'STOP kill switch is active'
jq -n --arg status "$status" --arg collectedAt "$(date --iso-8601=seconds)" --argjson checks "$checks" '{schemaVersion:1,mode:"read-only",status:$status,collectedAt:$collectedAt,checks:$checks,mutations:[],note:"This check does not create, resume, cancel, or restart a TaskFlow."}' > "$report"
cat "$report"
[[ "$status" == PASS ]] && exit 0 || exit 2
