#!/usr/bin/env bash
set -u -o pipefail
[[ $# -eq 3 ]] || { printf 'usage: %s <verification-result.json> <claim-set.json> <task-id>\n' "$0" >&2; exit 2; }
result="$1"; claims="$2"; task_id="$3"; root="$(cd "$(dirname "$0")/.." && pwd)"
blocked() { jq -n --arg task "$task_id" --arg reason "$1" '{status:"BLOCKED_EVALUATION",taskId:$task,summary:$reason,claims:[],limitations:[$reason]}'; exit 1; }
[[ -f "$result" && -f "$claims" ]] || blocked 'verification result or claim set missing'
bash "$root/verification/validate-claim-set.sh" "$claims" >/dev/null 2>&1 || blocked 'claim coverage gate failed'
jq -e '.status=="PASS" and (.checks|type=="array" and length>0) and all(.checks[]; .result=="pass" and (.evidence|type=="string" and length>0)) and ((.requiredFixes//[])|length==0)' "$result" >/dev/null 2>&1 || blocked 'independent verification is not PASS'
summary="$(jq -r '.summary // "Verified result"' "$result")"
jq -n --arg task "$task_id" --arg summary "$summary" --slurpfile claims "$claims" '{status:"VERIFIED",taskId:$task,summary:$summary,claims:$claims[0].claims,limitations:[]}'
