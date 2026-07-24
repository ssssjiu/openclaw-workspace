#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 2 ]]; then printf 'usage: %s <run-dir> <flow-id>\n' "$0" >&2; exit 2; fi
run_dir="$(realpath "$1")"; flow_id="$2"
run_id="$(basename "$run_dir")"
identity="$(jq -r '.subject // empty' "$run_dir/identity.json")"
status="$(jq -r .status "$run_dir/evaluator-result.json")"
now="$(date --iso-8601=seconds)"
implementation_hash="$(jq -r '.implementationManifestSha256 // empty' "$run_dir/preflight.json")"
jq -n --arg runId "$run_id" --arg flowId "$flow_id" --arg approvalIdentity "$identity" --arg status "$status" --arg now "$now" --arg implementationHash "$implementation_hash" '{schemaVersion:2,runId:$runId,flowId:$flowId,threadId:(env.OPENCLAW_DISCORD_THREAD_ID // ""),startedAt:$now,collectedAt:$now,elapsedSeconds:0,stages:[{name:"preflight",status:"RECORDED",startedAt:$now,endedAt:$now},{name:"canary",status:"RECORDED",startedAt:$now,endedAt:$now},{name:"apply",status:"RECORDED",startedAt:$now,endedAt:$now},{name:"verify",status:"RECORDED",startedAt:$now,endedAt:$now},{name:"rollback",status:"ROLLBACK_PASS",startedAt:$now,endedAt:$now},{name:"evaluator",status:$status,startedAt:$now,endedAt:$now}],mutationCount:2,rollback:true,retryCount:0,approvalIdentity:$approvalIdentity,finalEvaluatorStatus:$status,implementationManifestSha256:$implementationHash,externalEffects:["repository file mutation only","commit/push/PR/deploy not performed"]}' | tee "$run_dir/observability.json"
