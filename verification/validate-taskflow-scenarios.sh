#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 1 ]]; then printf 'usage: %s <scenario-evidence.json>\n' "$0" >&2; exit 2; fi
file="$1"
fail() { printf 'TASKFLOW_SCENARIO_BLOCKED: %s\n' "$1" >&2; exit 2; }
[[ -f "$file" ]] || fail 'scenario evidence missing'
jq -e 'type=="object" and .schemaVersion==1 and (.scenarios|type=="array" and length==6) and (.mutations|type=="array")' "$file" >/dev/null || fail 'scenario evidence schema invalid'
jq -e 'all(.scenarios[]; (.id|type=="string") and (.status|IN("PASS","BLOCKED","NOT_RUN")) and (.evidence|type=="string"))' "$file" >/dev/null || fail 'scenario item schema invalid'
jq -e '(.mutations|length)==0' "$file" >/dev/null || fail 'unexpected mutation recorded'
if jq -e 'any(.scenarios[]; .status=="NOT_RUN")' "$file" >/dev/null; then
  printf '%s\n' 'TASKFLOW_SCENARIO_PARTIAL: one or more scenarios remain NOT_RUN' >&2
  exit 1
fi
if jq -e 'any(.scenarios[]; .status=="BLOCKED")' "$file" >/dev/null; then
  printf '%s\n' 'TASKFLOW_SCENARIO_BLOCKED: one or more scenarios blocked' >&2
  exit 2
fi
printf '%s\n' 'TASKFLOW_SCENARIO_PASS'
