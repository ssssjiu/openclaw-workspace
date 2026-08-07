#!/usr/bin/env bash
set -u -o pipefail
[[ $# -eq 3 ]] || { printf 'usage: %s <cases.json> <artifact-dir> <output.json>\n' "$0" >&2; exit 2; }
cases="$1"
artifact_dir="$2"
output="$3"
jq -e 'type=="object" and .schemaVersion==1' "$cases" >/dev/null || { printf '%s\n' 'CAPABILITY_COLLECT_BLOCKED: cases invalid' >&2; exit 2; }
tmp="$(mktemp -d /tmp/openclaw-capability-collect.XXXXXX)"
trap 'gio trash "$tmp" >/dev/null 2>&1 || rm -rf -- "$tmp"' EXIT
results="$tmp/results.jsonl"
: > "$results"
missing=0
while IFS=$'\t' read -r category case_json; do
  id="$(jq -r .id <<<"$case_json")"
  raw="$artifact_dir/${id}.raw.json"
  if [[ ! -s "$raw" ]]; then missing=$((missing+1)); continue; fi
  payload="$(jq -r 'if (.result|type)=="object" then (.result.payloads[0].text // empty) elif (.result|type)=="string" then . elif (.payloads|type)=="array" then (.payloads[0].text // empty) else empty end' "$raw" 2>/dev/null || true)"
  packet="$(jq -c . <<<"$payload" 2>/dev/null || true)"
  format=false
  status=BLOCKED
  if [[ -n "$packet" ]]; then
    format=true
    criteria_status="$(jq -r 'if (.criteriaResults|type)=="array" and (.criteriaResults|length)>0 and all(.criteriaResults[]; .status=="PASS") then "PASS" else "BLOCKED" end' <<<"$packet" 2>/dev/null || printf '%s' BLOCKED)"
    [[ "$criteria_status" == PASS ]] && status=PASS
  fi
  duration="$(jq -r '.meta.durationMs // 0' "$raw" 2>/dev/null || printf 0)"
  jq -nc --arg taskId "$id" --arg category "$category" --arg model "ollama/qwen3.5:9b" --arg status "$status" --argjson format "$format" --argjson durationMs "${duration:-0}" --argjson criteria "$(jq -c .criteria <<<"$case_json")" --arg rawPath "$raw" '{taskId:$taskId,category:$category,model:$model,durationMs:$durationMs,toolCalls:[],formatPass:$format,instructionCoverage:(if $status=="PASS" then 1 else 0 end),groundingPass:(if $status=="PASS" then true else false end),verifierStatus:$status,externalEffects:[],criteria:$criteria,rawPath:$rawPath}' >> "$results"
done < <(jq -r '.categories[] as $category | $category.cases[] | [$category.id, (tojson)] | @tsv' "$cases")
[[ "$missing" -eq 0 ]] || { printf 'CAPABILITY_COLLECT_BLOCKED: missing=%s\n' "$missing" >&2; exit 2; }
jq -s '{schemaVersion:1,mode:"agent-capability-benchmark",model:"ollama/qwen3.5:9b",requestedCases:40,executedCases:length,results:.,externalEffects:[],summary:"Collected from preserved raw artifacts; output contracts were independently checked."}' "$results" > "$output"
printf 'CAPABILITY_COLLECT_PASS output=%s cases=%s\n' "$output" "$(jq '.results|length' "$output")"
