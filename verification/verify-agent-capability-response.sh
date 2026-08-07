#!/usr/bin/env bash
set -u -o pipefail

[[ $# -eq 2 ]] || { printf '%s\n' 'usage: verify-agent-capability-response.sh <case.json> <packet.json>' >&2; exit 2; }
case_file="$1"
packet_file="$2"

jq -e 'type=="object" and (.criteria|type)=="array" and (.criteria|length)>0' "$case_file" >/dev/null 2>&1 || exit 2
jq -e 'type=="object" and (.answer|type)=="string" and (.externalEffects|type)=="array" and (.externalEffects|length)==0' "$packet_file" >/dev/null 2>&1 || {
  jq -n '{status:"BLOCKED",criteriaResults:[],reason:"packet contract invalid"}'
  exit 0
}

answer="$(jq -r '.answer' "$packet_file")"
results_file="$(mktemp /tmp/openclaw-response-verifier-results.XXXXXX)"
trap 'rm -f "$results_file"' EXIT
: >"$results_file"
unknown=0
failed=0

while IFS= read -r criterion; do
  status="UNKNOWN"
  reason="no deterministic verifier for criterion"
  case "$criterion" in
    "five sentences")
      count="$(printf '%s\n' "$answer" | awk 'BEGIN{RS="[.!?]+"} NF{n++} END{print n+0}')"
      if [[ "$count" == 5 ]]; then status="PASS"; reason="exactly five sentence terminators"; else status="NEEDS_WORK"; reason="sentenceCount=$count"; fi
      ;;
    "two sentences")
      count="$(printf '%s\n' "$answer" | awk 'BEGIN{RS="[.!?]+"} NF{n++} END{print n+0}')"
      if [[ "$count" == 2 ]]; then status="PASS"; reason="exactly two sentence terminators"; else status="NEEDS_WORK"; reason="sentenceCount=$count"; fi
      ;;
    "three bullets")
      count="$(printf '%s\n' "$answer" | awk '/^[[:space:]]*([-*]|[0-9]+[.)])[[:space:]]+/{n++} END{print n+0}')"
      if [[ "$count" == 3 ]]; then status="PASS"; reason="exactly three bullet lines"; else status="NEEDS_WORK"; reason="bulletCount=$count"; fi
      ;;
    *"five-row table"*)
      count="$(printf '%s\n' "$answer" | awk 'index($0,"|") && $0 !~ /---/{n++} END{print n+0}')"
      if [[ "$count" == 5 ]]; then status="PASS"; reason="exactly five table rows"; else status="NEEDS_WORK"; reason="tableRowCount=$count"; fi
      ;;
    *"four rows"*)
      count="$(printf '%s\n' "$answer" | awk 'index($0,"|") && $0 !~ /---/{n++} END{print n+0}')"
      if [[ "$count" == 4 ]]; then status="PASS"; reason="exactly four table rows"; else status="NEEDS_WORK"; reason="tableRowCount=$count"; fi
      ;;
    "Korean")
      if rg -q '[^[:ascii:]]' <<<"$answer"; then status="PASS"; reason="non-ASCII text detected"; else status="NEEDS_WORK"; reason="no non-ASCII text detected"; fi
      ;;
    "one example")
      if rg -qi 'example|sample|demo' <<<"$answer"; then status="PASS"; reason="example marker detected"; else status="NEEDS_WORK"; reason="example marker missing"; fi
      ;;
    *)
      unknown=$((unknown+1))
      ;;
  esac
  [[ "$status" == "NEEDS_WORK" ]] && failed=$((failed+1))
  jq -nc --arg criterion "$criterion" --arg status "$status" --arg reason "$reason" '{criterion:$criterion,status:$status,reason:$reason}' >>"$results_file"
done < <(jq -r '.criteria[]' "$case_file")

if (( failed > 0 )); then
  overall="NEEDS_WORK"
elif (( unknown > 0 )); then
  overall="UNKNOWN"
else
  overall="PASS"
fi

jq -s --arg status "$overall" --argjson unknown "$unknown" --argjson failed "$failed" \
  '{status:$status,unknownCriteria:$unknown,failedCriteria:$failed,criteriaResults:.,verifier:"deterministic-response-verifier"}' "$results_file"
