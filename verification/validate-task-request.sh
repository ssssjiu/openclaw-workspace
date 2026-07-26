#!/usr/bin/env bash
set -u -o pipefail
[[ $# -eq 1 ]] || { printf 'usage: %s <request.json>\n' "$0" >&2; exit 2; }
file="$1"
fail() { printf 'REQUEST_INTAKE_BLOCKED: %s\n' "$1" >&2; exit 2; }
[[ -f "$file" ]] || fail 'request missing'
jq -e 'type=="object" and (.requestId|test("^[A-Za-z0-9._:-]{1,160}$")) and (.objective|type=="string" and length>0) and (.acceptanceCriteria|type=="array" and length>0) and all(.acceptanceCriteria[]; (.id|type=="string" and length>0) and (.description|type=="string" and length>0)) and (([.acceptanceCriteria[].id]|unique|length)==(.acceptanceCriteria|length)) and (.risk|IN("L1","L2","L3")) and (.approvalRequired|type=="boolean") and (.allowedEffects|type=="array") and (.forbiddenEffects|type=="array")' "$file" >/dev/null || fail 'request schema or criterion set invalid'
risk="$(jq -r .risk "$file")"; approval="$(jq -r .approvalRequired "$file")"
[[ "$risk" == L1 || "$approval" == true ]] || fail 'L2/L3 request requires approval'
printf '%s\n' 'REQUEST_INTAKE_PASS'
