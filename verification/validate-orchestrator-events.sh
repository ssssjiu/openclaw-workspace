#!/usr/bin/env bash
set -u -o pipefail

fixture="${1:-$(dirname "$0")/orchestrator-graph-fixture.json}"
fail() { printf 'ORCHESTRATOR_EVENTS_BLOCKED: %s\n' "$1" >&2; exit 2; }
[[ -f "$fixture" ]] || fail 'fixture missing'
jq -e '.graph.schemaVersion == 1 and (.graph.nodes|length > 0)' "$fixture" >/dev/null || fail 'graph missing'

declare -A deps state executions checkpoint
while IFS=$'\t' read -r node node_deps; do
  deps["$node"]="$node_deps"
done < <(jq -r '.graph.nodes[] | [.id, (.dependsOn | join(","))] | @tsv' "$fixture")

for scenario in partial_failure bounded_retry checkpoint_resume; do
  state=(); executions=(); checkpoint=()
  while IFS= read -r node; do state["$node"]=pending; executions["$node"]=0; done < <(printf '%s\n' "${!deps[@]}")
  while IFS= read -r node; do checkpoint["$node"]=1; state["$node"]=completed; done < <(jq -r --arg s "$scenario" '.scenarios[$s].checkpoint.completed[]? // empty' "$fixture")
  while IFS=$'\t' read -r node event attempt; do
    [[ -n "${deps[$node]+x}" ]] || fail "$scenario references unknown node $node"
    IFS=',' read -ra required <<< "${deps[$node]}"
    case "$event" in
      completed|failed|passed)
        for dep in "${required[@]}"; do
          [[ -z "$dep" ]] && continue
          [[ "${state[$dep]}" == completed ]] || fail "$scenario runs $node before dependency $dep completes"
        done
        ((executions["$node"]+=1))
        [[ "$event" == passed ]] && state["$node"]=completed || state["$node"]="$event"
        ;;
      skipped_checkpoint)
        [[ "${checkpoint[$node]+x}" ]] || fail "$scenario skips node without checkpoint: $node"
        [[ "$attempt" == 0 ]] || fail "$scenario checkpoint skip has nonzero attempt: $node"
        ;;
      blocked)
        blocked_dep=false
        for dep in "${required[@]}"; do
          [[ "${state[$dep]}" == failed || "${state[$dep]}" == blocked ]] && blocked_dep=true
        done
        [[ "$blocked_dep" == true ]] || fail "$scenario verifier blocked without failed dependency"
        state["$node"]=blocked
        ;;
      *) fail "$scenario has unsupported event $event" ;;
    esac
  done < <(jq -r --arg s "$scenario" '.scenarios[$s].events[] | [.node,.event,(.attempt|tostring)] | @tsv' "$fixture")
done
printf '%s\n' 'ORCHESTRATOR_EVENTS_PASS'
