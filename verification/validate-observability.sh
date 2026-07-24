#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 1 ]]; then printf 'usage: %s <observability.json>\n' "$0" >&2; exit 2; fi
file="$1"
[[ -f "$file" ]] || { printf 'OBSERVABILITY_BLOCKED: file missing\n' >&2; exit 2; }
jq -e 'type=="object" and .schemaVersion==2 and (.runId|type=="string" and length>0) and (.flowId|type=="string" and length>0) and (.elapsedSeconds|type=="number" and .>=0) and (.stages|type=="array" and length>0) and all(.stages[]; (.name|type=="string") and (.status|type=="string")) and (.mutationCount|type=="number" and .>=0) and (.rollback|type=="boolean") and (.retryCount|type=="number" and .>=0) and (.approvalIdentity|type=="string" and length>0) and (.finalEvaluatorStatus|IN("PASS","NEEDS_WORK","BLOCKED_EVALUATION","UNKNOWN")) and (.implementationManifestSha256|type=="string" and test("^[a-f0-9]{64}$"))' "$file" >/dev/null || { printf 'OBSERVABILITY_BLOCKED: schema invalid\n' >&2; exit 2; }
printf '%s\n' 'OBSERVABILITY_PASS'
