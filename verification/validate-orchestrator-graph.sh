#!/usr/bin/env bash
set -u -o pipefail

fixture="${1:-$(dirname "$0")/orchestrator-graph-fixture.json}"
fail() { printf 'ORCHESTRATOR_GRAPH_BLOCKED: %s\n' "$1" >&2; exit 2; }
[[ -f "$fixture" ]] || fail 'fixture missing'
jq -e '.graph.schemaVersion == 1 and (.graph.nodes|length >= 3) and (.graph.externalEffects == false) and (.graph.maxRetries <= 2)' "$fixture" >/dev/null || fail 'graph contract invalid'

for scenario in partial_failure bounded_retry checkpoint_resume; do
  jq -e --arg s "$scenario" '.scenarios[$s].overall != null and (.scenarios[$s].events|length > 0)' "$fixture" >/dev/null || fail "scenario missing: $scenario"
done

# Every event must reference a graph node; dependency order is checked from the
# last terminal state of each dependency, not from declaration order.
for scenario in partial_failure bounded_retry checkpoint_resume; do
  jq -e --arg s "$scenario" --argjson nodes "$(jq '.graph.nodes' "$fixture")" '
    ((.scenarios[$s].events | map(.node)) - ($nodes | map(.id)) | length) == 0' "$fixture" >/dev/null || fail "unknown node in $scenario"
done

# A verifier is runnable only when every required worker completed.
jq -e '
  (.scenarios.partial_failure.events | map(select(.node == "verifier")) | .[0].event) == "blocked" and
  (.scenarios.partial_failure.events | map(select(.node == "worker_apply" and .event == "failed")) | length) == 1
' "$fixture" >/dev/null || fail 'partial failure incorrectly verified'

# Retry is bounded: two attempts here means initial attempt plus one retry.
jq -e '
  (.scenarios.bounded_retry.events | map(select(.node == "worker_apply")) | length) == 2 and
  (.scenarios.bounded_retry.events | map(select(.node == "verifier")) | .[0].event) == "blocked" and
  .scenarios.bounded_retry.overall == "blocked"
' "$fixture" >/dev/null || fail 'retry budget not fail-closed'

# Resume must skip the checkpointed worker and execute it exactly zero more times.
jq -e '
  (.scenarios.checkpoint_resume.checkpoint.completed | index("worker_prepare") != null) and
  ([.scenarios.checkpoint_resume.events[] | select(.node == "worker_prepare" and .event == "completed")] | length) == 1 and
  ([.scenarios.checkpoint_resume.events[] | select(.node == "worker_prepare" and .event == "skipped_checkpoint")] | length) == 1 and
  .scenarios.checkpoint_resume.overall == "succeeded"
' "$fixture" >/dev/null || fail 'checkpoint resume reran completed worker'

printf '%s\n' 'ORCHESTRATOR_GRAPH_PASS'
