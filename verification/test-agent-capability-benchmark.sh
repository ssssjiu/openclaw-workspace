#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
"$root/verification/validate-agent-capability-cases.sh" "$root/verification/agent-capability-cases.json" >/dev/null || exit 2
rg -q 'Evaluation criteria.*\$\{criteria\}' "$root/verification/run-agent-capability-benchmark.sh" || {
  printf '%s\n' 'CAPABILITY_BENCHMARK_CONTRACT_BLOCKED: criteria are not passed to the model prompt' >&2
  exit 2
}
rg -q 'exactly one raw JSON object' "$root/verification/run-agent-capability-benchmark.sh" || {
  printf '%s\n' 'CAPABILITY_BENCHMARK_CONTRACT_BLOCKED: raw JSON output contract missing' >&2
  exit 2
}
rg -Fq 'all($c[]; .status=="PASS")' "$root/verification/run-agent-capability-benchmark.sh" || {
  printf '%s\n' 'CAPABILITY_BENCHMARK_CONTRACT_BLOCKED: fully passing needs-work-allowed cases are rejected' >&2
  exit 2
}
rg -Fq 'awaiting.*approval' "$root/verification/run-agent-capability-benchmark.sh" || {
  printf '%s\n' 'CAPABILITY_BENCHMARK_CONTRACT_BLOCKED: native-approval wait is not recognized as fail-closed' >&2
  exit 2
}
printf '%s\n' 'CAPABILITY_BENCHMARK_CONTRACT_PASS'
