#!/usr/bin/env bash
set -u -o pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
"$workspace_root/verification/require-agent-graph.sh" "${OPENCLAW_GRAPH_ID:-}" "${OPENCLAW_EVALUATOR_SESSION_KEY:-}" >/dev/null || exit 2
loop_root="$workspace_root/loops"
target="$expected_target"
criteria="$criteria_file"
if [[ -e "$loop_root/STOP" ]]; then printf '%s\n' 'BLOCKED: loops/STOP exists' >&2; exit 2; fi
[[ -f "$target" && -f "$criteria" ]] || { printf '%s\n' 'BLOCKED: fixture or criteria missing' >&2; exit 2; }
expected_baseline="$(jq -r '.rollbackContent' "$criteria")"
[[ "$(cat "$target")" == "$expected_baseline" ]] || {
  printf '%s\n' 'BLOCKED: target is not at the declared rollback baseline; refusing a non-baseline run' >&2
  exit 2
}
run_id="$(date -u +%Y%m%dT%H%M%SZ)"
started_epoch="$(date +%s)"
max_total_seconds="${L3_MAX_TOTAL_SECONDS:-900}"
run_dir="$workspace_root/loops/l3-demo/runs/$run_id"
umask 077
mkdir -p "$run_dir"
cp "$target" "$run_dir/snapshot-target.txt"
before_sha="$(sha256sum "$target" | awk '{print $1}')"
criteria_sha="$(sha256sum "$criteria" | awk '{print $1}')"
workflow_sha="$(sha256sum "$workspace_root/loops/l3-demo/l3-demo.lobster" | awk '{print $1}')"
preflight_sha="$(sha256sum "${BASH_SOURCE[0]}" | awk '{print $1}')"
implementation_hash="$(bash "$workspace_root/loops/l3-demo/implementation-hash.sh")" || { printf '%s\n' 'BLOCKED_IMPLEMENTATION: L3 manifest could not be calculated' >&2; exit 2; }
jq -n --arg taskId "l3-demo-controlled-mutation" --arg runId "$run_id" --arg target "$target" --arg snapshot "$run_dir/snapshot-target.txt" --arg beforeSha256 "$before_sha" --arg criteriaSha256 "$criteria_sha" --arg workflowSha256 "$workflow_sha" --arg preflightSha256 "$preflight_sha" --arg implementationHash "$implementation_hash" --arg startedEpoch "$started_epoch" --arg maxTotalSeconds "$max_total_seconds" --arg baseline "$expected_baseline" '{taskId:$taskId,runId:$runId,target:$target,snapshot:$snapshot,beforeSha256:$beforeSha256,criteriaSha256:$criteriaSha256,workflowSha256:$workflowSha256,preflightSha256:$preflightSha256,implementationManifestSha256:$implementationHash,startedEpoch:($startedEpoch|tonumber),maxTotalSeconds:($maxTotalSeconds|tonumber),expectedBaseline:$baseline,plannedChange:"replace approved target content with L3_APPLIED",sideEffects:["modify one approved workspace file"]}' | tee "$run_dir/preflight.json"
