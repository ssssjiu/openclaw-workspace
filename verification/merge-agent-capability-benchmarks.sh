#!/usr/bin/env bash
set -u -o pipefail
[[ $# -ge 2 ]] || { printf 'usage: %s <output.json> <batch.json>...\n' "$0" >&2; exit 2; }
output="$1"
shift
for file in "$@"; do
  jq -e 'type=="object" and .mode=="agent-capability-benchmark" and (.results|type=="array")' "$file" >/dev/null || { printf 'CAPABILITY_MERGE_BLOCKED: invalid %s\n' "$file" >&2; exit 2; }
done
jq -s '{schemaVersion:1,mode:"agent-capability-benchmark-merged",models:(map(.model)|unique),requestedCases:(map(.requestedCases)|add),executedCases:(map(.executedCases)|add),results:(map(.results[])|sort_by(.taskId)),externalEffects:[],summary:"Merged read-only capability benchmark batches; independent verification remains required."}' "$@" > "$output"
printf 'CAPABILITY_MERGE_PASS output=%s\n' "$output"
