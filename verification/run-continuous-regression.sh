#!/usr/bin/env bash
set -u -o pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
stamp="$(date -u +%Y%m%dT%H%M%SZ)"
run_dir="$root/verification/regression-runs/$stamp"
mkdir -p "$run_dir"
fail() { printf 'CONTINUOUS_REGRESSION_BLOCKED: %s\n' "$1" >&2; exit 2; }

"$root/verification/aggregate-structural-trends.sh" "$run_dir/structural-trends.json" > "$run_dir/aggregate.stdout" || fail 'trend aggregation failed'
"$root/verification/run-structural-regression.sh" > "$run_dir/structural-regression.txt" || fail 'structural regression failed'
"$root/verification/validate-agent-orchestrator-runtime.sh" > "$run_dir/agent-runtime.json" || fail 'agent runtime gate failed'
jq -e '.orchestratorGraph.coverageStatus == "PASS" and .taskflow.pass == 6 and .taskflow.notRun == 0 and .adapterPolicy.externalDeliveryAllowed == false' "$run_dir/structural-trends.json" >/dev/null || fail 'trend acceptance criteria failed'
jq -n --arg stamp "$stamp" --arg status PASS --arg dir "$run_dir" '{schemaVersion:1,status:$status,runId:$stamp,evidenceDir:$dir,mutations:[],externalEffects:[]}' > "$run_dir/result.json"
cat "$run_dir/result.json"
