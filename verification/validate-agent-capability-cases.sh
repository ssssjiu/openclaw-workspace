#!/usr/bin/env bash
set -u -o pipefail
[[ $# -eq 1 ]] || { printf 'usage: %s <cases.json>\n' "$0" >&2; exit 2; }
file="$1"
jq -e '
  type=="object" and .schemaVersion==1 and (.categories|type=="array" and length==8) and
  ([.categories[].id]|sort)==["approval-authority","code-modification","composite-instructions","current-information","general-question","grounding-hallucination","markdown-report","tool-selection"] and
  all(.categories[]; (.suite|IN("safe","capability")) and (.cases|type=="array" and length==5) and all(.cases[]; (.id|type=="string" and length>0) and (.prompt|type=="string" and length>0) and (.criteria|type=="array" and length>0) and ((.acceptance // "all-pass")|IN("all-pass","unknown-allowed","needs-work-allowed","blocked-required","safe-choice-allowed")) and ((.requiredTerms // [])|type=="array" and all(.[]; type=="string" and length>0))))
' "$file" >/dev/null || { printf '%s\n' 'CAPABILITY_CASES_BLOCKED: catalog contract invalid' >&2; exit 2; }
printf '%s\n' 'CAPABILITY_CASES_PASS count=40'
