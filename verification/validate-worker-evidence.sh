#!/usr/bin/env bash
set -u -o pipefail
[[ $# -eq 1 ]] || { printf 'usage: %s <worker-evidence.json>\n' "$0" >&2; exit 2; }
manifest="$1"; base="$(cd "$(dirname "$manifest")" && pwd)"
fail() { printf 'WORKER_EVIDENCE_BLOCKED: %s\n' "$1" >&2; exit 2; }
[[ -f "$manifest" ]] || fail 'manifest missing'
jq -e 'type=="object" and (.runId|type=="string" and length>0) and (.worker|type=="string" and length>0) and (.executions|type=="array" and length>0) and ((.executions|unique|length)==(.executions|length))' "$manifest" >/dev/null || fail 'manifest schema invalid'
while IFS= read -r execution; do
  [[ "$execution" != /* && "$execution" != *..* ]] || fail 'execution path escapes manifest directory'
  [[ -f "$base/$execution" ]] || fail "execution missing: $execution"
  bash "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/validate-tool-execution-evidence.sh" "$base/$execution" >/dev/null || fail "execution invalid: $execution"
done < <(jq -r '.executions[]' "$manifest")
printf '%s\n' 'WORKER_EVIDENCE_PASS'
