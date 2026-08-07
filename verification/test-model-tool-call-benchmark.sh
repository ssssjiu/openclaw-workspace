#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d /tmp/openclaw-model-benchmark-test.XXXXXX)"
trap 'gio trash "$tmp" >/dev/null 2>&1 || rm -rf -- "$tmp"' EXIT
fake="$tmp/ollama"
printf '%s\n' '#!/usr/bin/env bash' 'if [[ "$1" == list ]]; then echo '\''NAME ID SIZE'\''; echo '\''fake-model fake 1B'\''; else printf %s '\''{"name":"report_status","arguments":{"status":"ready","reason":"contract-test"}}'\''; fi' > "$fake"
chmod +x "$fake"
PATH="$tmp:$PATH" OPENCLAW_BENCHMARK_MODELS=fake-model OPENCLAW_BENCHMARK_ATTEMPTS=2 \
  bash "$root/verification/run-model-tool-call-benchmark.sh" > "$tmp/result.json" || { printf 'MODEL_BENCHMARK_TEST_BLOCKED: benchmark failed\n' >&2; exit 2; }
jq -e '.toolsExecuted==false and .externalEffects==[] and .totalAttempts==2 and .successfulAttempts==2 and .models[0].status=="PASS"' "$tmp/result.json" >/dev/null || { printf 'MODEL_BENCHMARK_TEST_BLOCKED: contract invalid\n' >&2; exit 2; }
printf 'MODEL_TOOL_CALL_BENCHMARK_TEST_PASS\n'
