#!/usr/bin/env bash
set -u -o pipefail
run_dir="${1:-}"
if [[ -z "$run_dir" && ! -t 0 ]]; then
  input="$(cat)"
  run_dir="$(printf '%s\n' "$input" | tail -n 1)"
fi
[[ -d "$run_dir" ]] || { printf 'usage: %s <run-dir>\n' "$0" >&2; exit 2; }
now="$(date --iso-8601=seconds)"
jq -n --arg runId "$(basename "$run_dir")" --arg now "$now" '{schemaVersion:1,runId:$runId,checkedAt:$now,scenarios:[
  {id:"gateway-restart-recovery",status:"NOT_RUN",evidence:"not executed: restarting Gateway would interrupt the active test flow"},
  {id:"approval-resume",status:"NOT_RUN",evidence:"this evidence writer does not observe a native approval resume; requires a dedicated approved flow with explicit resume metadata"},
  {id:"duplicate-request",status:"NOT_RUN",evidence:"requires two controlled requests with the same requestId"},
  {id:"revision-conflict",status:"NOT_RUN",evidence:"requires a dedicated stale-revision resume attempt"},
  {id:"timeout-retry-budget",status:"NOT_RUN",evidence:"requires a dedicated bounded timeout workflow"},
  {id:"process-recovery",status:"NOT_RUN",evidence:"requires controlled process interruption and durable-state resume"}
],mutations:[],externalEffects:[],summary:"This evidence writer records only observed scenario results; no state-changing scenario was executed, so all scenarios remain NOT_RUN."}' | tee "$run_dir/scenario-evidence.json"
