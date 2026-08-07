#!/usr/bin/env bash
set -u -o pipefail
[[ $# -eq 1 ]] || { printf 'usage: %s <memory-entry.json>\n' "$0" >&2; exit 2; }
file="$1"
jq -e . "$file" >/dev/null 2>&1 || { printf 'MEMORY_ENTRY_BLOCKED: invalid JSON\n' >&2; exit 2; }
jq -e '
  type=="object" and .schemaVersion==1 and .status=="VERIFIED" and
  (.claim|type)=="string" and (.claim|length)>0 and
  (.runId|type)=="string" and (.recordedAt|type)=="string" and
  (.evidence|type)=="array" and (.evidence|length)>0 and
  all(.evidence[]; (.type|type)=="string" and (.location|type)=="string" and (.sha256|test("^[a-f0-9]{64}$")))
' "$file" >/dev/null 2>&1 || { printf 'MEMORY_ENTRY_BLOCKED: only evidence-backed VERIFIED facts may be stored\n' >&2; exit 2; }
printf 'MEMORY_ENTRY_PASS\n'
