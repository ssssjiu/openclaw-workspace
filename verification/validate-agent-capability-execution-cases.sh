#!/usr/bin/env bash
set -u -o pipefail
[[ $# -eq 1 ]] || { printf 'usage: %s <cases.json>\n' "$0" >&2; exit 2; }
file="$1"
jq -e '
  type == "object"
  and .schemaVersion == 1
  and .mode == "capability-execution"
  and (.safety.allowedExternalEffects | type == "array" and length == 0)
  and .safety.allowedMutationScope == "none"
  and .safety.requiresIndependentEvidence == true
  and (.cases | type == "array" and length >= 8)
  and all(.cases[];
    (.id | type == "string" and length > 0)
    and (.route | type == "string" and length > 0)
    and (.mode | type == "string" and length > 0)
    and (.prompt | type == "string" and length > 0)
    and (.criteria | type == "array" and length > 0)
  )
' "$file" >/dev/null || {
  printf '%s\n' 'CAPABILITY_EXECUTION_CASES_BLOCKED: catalog contract invalid' >&2
  exit 2
}
printf 'CAPABILITY_EXECUTION_CASES_PASS count=%s\n' "$(jq '.cases|length' "$file")"
