#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
run_id="${TASKFLOW_TEST_RUN_ID:-$(date -u +%Y%m%dT%H%M%SZ)}"
run_dir="$root/taskflow-test-runs/$run_id"
mkdir -p "$run_dir"
[[ ! -e "$root/../loops/STOP" ]] || { printf '%s\n' 'BLOCKED: STOP kill switch active' >&2; exit 2; }
jq -n --arg runId "$run_id" --arg runDir "$run_dir" --arg startedAt "$(date --iso-8601=seconds)" '{schemaVersion:1,runId:$runId,runDir:$runDir,startedAt:$startedAt,sideEffects:["write evidence under verification/taskflow-test-runs only"],forbiddenEffects:["workspace application mutation","git mutation","external delivery","restart","install","push","deployment"]}' | tee "$run_dir/preflight.json"
printf '%s\n' "$run_dir"
