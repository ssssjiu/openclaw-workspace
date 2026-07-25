#!/usr/bin/env bash
set -u -o pipefail

if [[ $# -ne 1 ]]; then
  printf 'usage: %s <claim-evidence.json>\n' "$0" >&2
  exit 2
fi
file="$1"
fail() { printf 'CLAIM_EVIDENCE_BLOCKED: %s\n' "$1" >&2; exit 2; }
[[ -f "$file" ]] || fail 'claim evidence file missing'
jq -e '
  type == "object" and
  (.status | IN("VERIFIED", "INFERRED", "UNKNOWN", "BLOCKED_EVALUATION")) and
  (.claim | type == "string" and length > 0) and
  (.evidence | type == "array") and
  (.evidence | all(
    type == "object" and
    (.type | IN("file", "command", "url", "task", "log")) and
    (.location | type == "string" and length > 0) and
    (.retrievedAt | type == "string" and test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T"))
  ))
' "$file" >/dev/null || fail 'claim evidence shape invalid'
status="$(jq -r .status "$file")"
if [[ "$status" == VERIFIED && "$(jq '.evidence|length' "$file")" == 0 ]]; then
  fail 'VERIFIED claim has no evidence'
fi
if [[ "$status" == INFERRED && "$(jq '.evidence|length' "$file")" == 0 ]]; then
  fail 'INFERRED claim has no source evidence'
fi
printf '%s\n' 'CLAIM_EVIDENCE_PASS'
