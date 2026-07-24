#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
fail() { printf 'STRUCTURAL_REGRESSION_BLOCKED: %s\n' "$1" >&2; exit 2; }
graph_output="$($root/verification/validate-orchestrator-graph.sh)" || fail 'graph contract failed'
event_output="$($root/verification/validate-orchestrator-events.sh)" || fail 'graph event ordering failed'
scenario="$root/verification/taskflow-test-runs/manual-20260723T052500Z/scenario-evidence-v2.json"
scenario_output="$($root/verification/validate-taskflow-scenarios.sh "$scenario")" || fail 'TaskFlow scenario contract failed'
jq -e '.contracts.git_commit.external == false and .contracts.git_push.external == true and .contracts.pull_request.external == true and .contracts.deployment.external == true' "$root/contracts/side-effect-contracts.json" >/dev/null || fail 'external adapter isolation contract failed'
printf '%s\n' 'STRUCTURAL_REGRESSION_PASS'
printf '%s\n' "$graph_output"
printf '%s\n' "$event_output"
printf '%s\n' "$scenario_output"
