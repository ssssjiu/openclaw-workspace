#!/usr/bin/env bash
set -u -o pipefail
[[ $# -eq 1 ]] || { printf 'usage: %s <claims.json>\n' "$0" >&2; exit 2; }
file="$1"
fail() { printf 'CLAIM_COVERAGE_BLOCKED: %s\n' "$1" >&2; exit 2; }
[[ -f "$file" ]] || fail 'claim set missing'
jq -e 'type=="object" and (.claims|type=="array" and length>0) and (([.claims[].id]|unique|length)==(.claims|length)) and (([.claims[].criterionId]|unique|length)==(.claims|length)) and all(.claims[]; (.id|type=="string" and length>0) and (.criterionId|type=="string" and length>0) and (.claim|type=="string" and length>0) and (.status|IN("VERIFIED","INFERRED","UNKNOWN","BLOCKED_EVALUATION")) and (.evidence|type=="array") and ((.status|IN("UNKNOWN","BLOCKED_EVALUATION")) or (.evidence|length>0)))' "$file" >/dev/null || fail 'claim coverage or evidence mapping invalid'
printf '%s\n' 'CLAIM_COVERAGE_PASS'
