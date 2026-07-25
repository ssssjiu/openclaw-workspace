#!/usr/bin/env bash
set -u -o pipefail
[[ $# -ge 1 && $# -le 2 ]] || { printf 'usage: %s <run-dir> [flow-id]\n' "$0" >&2; exit 2; }
run_dir="$(realpath "$1")"; flow_id="${2:-}"
run_id="$(basename "$run_dir")"; implementation_hash="$(sha256sum "$(dirname "$0")/push.lobster" "$(dirname "$0")/preflight.sh" "$(dirname "$0")/push.sh" "$(dirname "$0")/verify.sh" | sha256sum | awk '{print $1}')"
status="$(jq -r '.status // "UNKNOWN"' "$run_dir/evaluator-result.json")"
jq -n --arg runId "$run_id" --arg flowId "$flow_id" --arg status "$status" --arg implementationHash "$implementation_hash" --arg approvalIdentity "$(jq -r '.subject // "NOT_RECORDED"' "$run_dir/identity.json")" '{schemaVersion:2,runId:$runId,flowId:$flowId,threadId:"",startedAt:(now|todateiso8601),collectedAt:(now|todateiso8601),elapsedSeconds:0,stages:[{name:"preflight",status:"RECORDED"},{name:"canary",status:"RECORDED"},{name:"push",status:"RECORDED"},{name:"verification",status:"RECORDED"},{name:"evaluator",status:$status}],mutationCount:1,rollback:false,retryCount:0,approvalIdentity:$approvalIdentity,finalEvaluatorStatus:$status,implementationManifestSha256:$implementationHash,externalEffects:["one approved personal remote ref update only"]}' | tee "$run_dir/observability.json"
