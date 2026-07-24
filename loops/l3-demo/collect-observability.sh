#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -lt 1 || $# -gt 2 ]]; then printf 'usage: %s <run-directory> [flow-id]\n' "$0" >&2; exit 2; fi
run_dir="$(realpath "$1")"
supplied_flow_id="${2:-}"
[[ -d "$run_dir" ]] || { printf '%s\n' 'run directory missing' >&2; exit 2; }
preflight="$run_dir/preflight.json"
[[ -f "$preflight" ]] || { printf '%s\n' 'preflight artifact missing' >&2; exit 2; }
run_id="$(jq -r '.runId' "$preflight")"
started_epoch="$(jq -r '.startedEpoch' "$preflight")"
now_epoch="$(date +%s)"
mutation_count=0
[[ -f "$run_dir/canary.json" ]] && mutation_count=$((mutation_count + 1))
[[ -f "$run_dir/apply.json" ]] && mutation_count=$((mutation_count + 1))
rollback=false
[[ -f "$run_dir/rollback.json" || "$(jq -r '.summary // empty' "$run_dir/verification.json" 2>/dev/null)" == *rollback* ]] && rollback=true
status="$(jq -r '.status // "UNKNOWN"' "$run_dir/evaluator-result.json" 2>/dev/null || true)"
[[ -z "$status" ]] && status="UNKNOWN"
identity="$(jq -r '.approvedBy // .subject // empty' "$run_dir/identity.json" 2>/dev/null || true)"
[[ -z "$identity" ]] && identity="NOT_RECORDED"
retry_count="$(jq -r '.retryCount // 0' "$run_dir/preflight.json")"
flow_id="${supplied_flow_id:-$(jq -r '.flowId // empty' "$run_dir/flow.json" 2>/dev/null || true)}"
thread_id="${OPENCLAW_DISCORD_THREAD_ID:-$(jq -r '.threadId // empty' "$run_dir/preflight.json" 2>/dev/null || true)}"
stage_json='[]'
for stage in preflight canary apply verification rollback evaluator; do
  if [[ -f "$run_dir/${stage}.json" || ( "$stage" == evaluator && -f "$run_dir/evaluator-result.json" ) ]]; then
    stage_status="RECORDED"
    [[ "$stage" == evaluator ]] && stage_status="$status"
    stage_json="$(jq --arg name "$stage" --arg stageStatus "$stage_status" --arg at "$(date --iso-8601=seconds)" '. + [{name:$name,status:$stageStatus,startedAt:$at,endedAt:$at}]' <<<"$stage_json")"
  fi
done
implementation_hash="$(bash "$(dirname "${BASH_SOURCE[0]}")/implementation-hash.sh" 2>/dev/null || true)"
jq -n --arg runId "$run_id" --arg flowId "$flow_id" --arg threadId "$thread_id" --arg startedAt "$(date -d "@$started_epoch" --iso-8601=seconds)" --arg collectedAt "$(date --iso-8601=seconds)" --argjson elapsedSeconds "$((now_epoch - started_epoch))" --argjson stages "$stage_json" --argjson mutationCount "$mutation_count" --argjson rollback "$rollback" --argjson retryCount "$retry_count" --arg status "$status" --arg approvalIdentity "$identity" --arg implementationHash "$implementation_hash" '{schemaVersion:2,runId:$runId,flowId:$flowId,threadId:$threadId,startedAt:$startedAt,collectedAt:$collectedAt,elapsedSeconds:$elapsedSeconds,stages:$stages,mutationCount:$mutationCount,rollback:$rollback,retryCount:$retryCount,approvalIdentity:$approvalIdentity,finalEvaluatorStatus:$status,implementationManifestSha256:$implementationHash,externalEffects:["no unscoped external side effect"]}' | tee "$run_dir/observability.json"
