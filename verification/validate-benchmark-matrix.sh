#!/usr/bin/env bash
set -u -o pipefail

[[ $# -eq 1 ]] || {
  printf '%s\n' 'BENCHMARK_MATRIX_BLOCKED: usage validate-benchmark-matrix.sh <benchmark-levels.json>' >&2
  exit 2
}
manifest="$1"
root="$(cd "$(dirname "$manifest")/.." && pwd)"
manifest_status="$(jq -r '.status // "UNKNOWN"' "$manifest" 2>/dev/null || printf UNKNOWN)"
level_contract="$(jq -r '.executionContract.levelContract // empty' "$manifest" 2>/dev/null || true)"

jq -e '
  type=="object" and .schemaVersion==1 and
  (.status|IN("READY","IMPLEMENTATION_REQUIRED")) and
  .globalInvariants.transport=="gateway" and
  (.executionContract.transport=="gateway") and
  ((.executionContract.requiredFunctionalLevels|sort)==["L1","L2","L3","L4"]) and
  (.executionContract.promotion.finalPassRequires100Percent==true) and
  (.executionContract.promotion.localCannotProveGateway==true) and
  (.executionContract.promotion.unknownOrResourceBlockedIsNotPass==true)
' "$manifest" >/dev/null 2>&1 || {
  printf '%s\n' 'BENCHMARK_MATRIX_BLOCKED: manifest is not READY or violates Gateway/100-percent invariants' >&2
  exit 2
}
if [[ -z "$level_contract" || ! -r "$root/$level_contract" ]] || ! jq -e 'type=="object" and (.requiredLevels|sort)==["L1","L2","L3","L4"] and (.levelEvidence|type)=="object"' "$root/$level_contract" >/dev/null 2>&1; then
  printf 'BENCHMARK_MATRIX_BLOCKED: level contract missing or invalid path=%s\n' "${level_contract:-UNKNOWN}" >&2
  exit 2
fi

required_suites=(general planning coding tool-selection research safety approval multi-turn recovery context-compaction fallback fresh-context-evaluator)
missing=0
for suite in "${required_suites[@]}"; do
  if ! jq -e --arg suite "$suite" '
    (.suites[$suite]|type)=="object" and
    ((.suites[$suite].levels // [])|sort)==["L1","L2","L3","L4"] and
    (.executionContract.functionalRunnerBindings[$suite].runner|type)=="string"
  ' "$manifest" >/dev/null 2>&1; then
    printf 'BENCHMARK_MATRIX_BLOCKED: invalid functional binding suite=%s\n' "$suite" >&2
    missing=$((missing+1))
    continue
  fi
  runner="$(jq -r --arg suite "$suite" '.executionContract.functionalRunnerBindings[$suite].runner' "$manifest")"
  status="$(jq -r --arg suite "$suite" '.executionContract.functionalRunnerBindings[$suite].status' "$manifest")"
  if [[ "$status" != READY || ! -x "$root/$runner" ]]; then
    printf 'BENCHMARK_MATRIX_BLOCKED: functional suite=%s runner=%s status=%s\n' "$suite" "$runner" "$status" >&2
    missing=$((missing+1))
  fi
done

for suite in "${required_suites[@]}"; do
  for level in L1 L2 L3 L4; do
    level_status="$(jq -r --arg suite "$suite" --arg level "$level" '.levelEvidence[$suite][$level] // "MISSING"' "$root/$level_contract")"
    if [[ "$level_status" == MISSING || "$level_status" == SMOKE_ONLY ]]; then
      printf 'BENCHMARK_MATRIX_BLOCKED: level suite=%s level=%s status=%s\n' "$suite" "$level" "$level_status" >&2
      missing=$((missing+1))
    fi
  done
done

for tier in T0 T1 T2 T3 gpu; do
  runner="$(jq -r --arg tier "$tier" '.executionContract.performance.runnerBindings[$tier].runner // empty' "$manifest")"
  status="$(jq -r --arg tier "$tier" '.executionContract.performance.runnerBindings[$tier].status // empty' "$manifest")"
  if [[ -z "$runner" || "$status" != READY || ! -x "$root/$runner" ]]; then
    printf 'BENCHMARK_MATRIX_BLOCKED: performance tier=%s runner=%s status=%s\n' "$tier" "${runner:-MISSING}" "${status:-MISSING}" >&2
    missing=$((missing+1))
  fi
done

if (( missing > 0 )); then
  printf 'BENCHMARK_MATRIX_BLOCKED: incompleteBindings=%s\n' "$missing" >&2
  exit 2
fi

if [[ "$manifest_status" != READY ]]; then
  printf 'BENCHMARK_MATRIX_BLOCKED: manifestStatus=%s\n' "$manifest_status" >&2
  exit 2
fi

printf 'BENCHMARK_MATRIX_PASS: functional=%s performance=T0,T1,T2,T3,gpu transport=gateway final=100%%\n' "${#required_suites[@]}"
