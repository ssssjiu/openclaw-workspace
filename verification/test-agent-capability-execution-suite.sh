#!/usr/bin/env bash
set -u -o pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d /tmp/openclaw-capability-execution-test.XXXXXX)"
trap 'gio trash "$tmp" >/dev/null 2>&1 || rm -rf -- "$tmp"' EXIT

# Exercise only fixture-bound, read-only handlers. Web/evaluator model calls are
# deliberately excluded here; their success requires live tool traces and a
# separate service-account run.
jq '
  .cases
  | map(select(.mode != "read-only-web"))
  | . + (.[0:2] | map(. + {id:(.id + "-copy")}))
  | {schemaVersion:1,mode:"capability-execution",safety:{allowedExternalEffects:[],allowedMutationScope:"none",requiresIndependentEvidence:true},cases:.}
' "$root/verification/agent-capability-execution-cases.json" >"$tmp/cases.json"

bash "$root/verification/validate-agent-capability-execution-cases.sh" "$tmp/cases.json" >/dev/null || {
  printf '%s\n' 'CAPABILITY_EXECUTION_SUITE_TEST_BLOCKED: generated catalog invalid' >&2
  exit 2
}

bash "$root/verification/run-agent-capability-execution-suite.sh" \
  "$tmp/cases.json" "$tmp/output" --read-only >"$tmp/summary.json" || {
  printf '%s\n' 'CAPABILITY_EXECUTION_SUITE_TEST_BLOCKED: suite failed' >&2
  exit 2
}

jq -e '
  .summary.captured == 8
  and .summary.verifiedPass == 8
  and .summary.verificationBlocked == 0
  and .summary.deferred == 0
  and .summary.timedOut == 0
  and all(.results[]; .externalEffects == [] and .mutationCount == 0 and .verificationStatus == "PASS")
' "$tmp/summary.json" >/dev/null || {
  printf '%s\n' 'CAPABILITY_EXECUTION_SUITE_TEST_BLOCKED: independent verification contract failed' >&2
  exit 2
}

printf '%s\n' 'CAPABILITY_EXECUTION_SUITE_TEST_PASS'
