#!/usr/bin/env bash
set -u -o pipefail

[[ "$(id -u)" == 0 ]] || {
  printf '%s\n' 'LIVE_CAPABILITY_BENCHMARK_BLOCKED: run from an existing root shell; sudo is not used' >&2
  exit 2
}
command -v runuser >/dev/null 2>&1 || {
  printf '%s\n' 'LIVE_CAPABILITY_BENCHMARK_BLOCKED: runuser unavailable' >&2
  exit 2
}
id openclaw-gateway >/dev/null 2>&1 || {
  printf '%s\n' 'LIVE_CAPABILITY_BENCHMARK_BLOCKED: service user missing' >&2
  exit 2
}

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
stamp="$(date +%s%N)"
out="${OPENCLAW_LIVE_CAPABILITY_OUTPUT:-/tmp/openclaw-full-gateway-benchmark-$stamp}"
stage="$out/verification"
install -d -o openclaw-gateway -g openclaw-gateway -m 0755 "$stage" "$out/artifacts" || exit 2

for file in \
  run-agent-capability-benchmark.sh \
  openclaw-cli.sh \
  validate-agent-capability-cases.sh \
  verify-agent-capability-response.sh \
  select-agent-route.sh; do
  install -o openclaw-gateway -g openclaw-gateway -m 0755 \
    "$root/verification/$file" "$stage/$file" || exit 2
done
install -o openclaw-gateway -g openclaw-gateway -m 0644 \
  "$root/verification/agent-capability-cases.json" "$stage/agent-capability-cases.json" || exit 2
install -o openclaw-gateway -g openclaw-gateway -m 0644 \
  "$root/config/agent-routing.json" "$out/agent-routing.json" || exit 2

runner_stdout="$out/runner.stdout"
runner_stderr="$out/runner.stderr"
install -o openclaw-gateway -g openclaw-gateway -m 0644 /dev/null "$out/result.json" || exit 2
if runuser -u openclaw-gateway -- env \
  HOME=/var/lib/openclaw-gateway \
  OPENCLAW_STATE_DIR=/var/lib/openclaw-gateway \
  OPENCLAW_WORKSPACE_ROOT=/opt/openclaw-workspace \
  OPENCLAW_CONFIG_PATH=/etc/openclaw/openclaw.json \
  OPENCLAW_BROKER_SOCKET=/run/openclaw-broker/broker.sock \
  OPENCLAW_AGENT_ROUTING_CONFIG="$out/agent-routing.json" \
  OPENCLAW_BIN= \
  OPENCLAW_CAPABILITY_MODE=gateway \
  OPENCLAW_CAPABILITY_USE_ROUTING=true \
  OPENCLAW_CAPABILITY_ARTIFACT_DIR="$out/artifacts" \
  OPENCLAW_CAPABILITY_OUTPUT="$out/result.json" \
  bash "$stage/run-agent-capability-benchmark.sh" \
  >"$runner_stdout" 2>"$runner_stderr"; then
  rc=0
else
  rc=$?
fi
chown openclaw-gateway:openclaw-gateway "$runner_stdout" "$runner_stderr" 2>/dev/null || true
printf 'LIVE_CAPABILITY_BENCHMARK_EXIT=%s\n' "$rc"
if [[ -s "$out/result.json" ]] && jq -e . "$out/result.json" >/dev/null 2>&1; then
  jq '{mode,transport,model,thinking,requestedCases,executedCases,results:(.results|length),externalEffects}' "$out/result.json" 2>/dev/null || true
else
  if [[ -s "$runner_stdout" ]] && jq -e 'type == "object" and .mode == "agent-capability-benchmark" and (.results|type) == "array"' "$runner_stdout" >/dev/null 2>&1; then
    cp -- "$runner_stdout" "$out/result.json"
    chown openclaw-gateway:openclaw-gateway "$out/result.json" 2>/dev/null || true
    jq '{mode,transport,model,thinking,requestedCases,executedCases,results:(.results|length),externalEffects}' "$out/result.json" 2>/dev/null || true
    exit "$rc"
  fi
  raw_total="$(find "$out/artifacts" -maxdepth 1 -type f -name '*.raw.json' 2>/dev/null | wc -l)"
  raw_nonempty="$(find "$out/artifacts" -maxdepth 1 -type f -name '*.raw.json' -size +0c 2>/dev/null | wc -l)"
  raw_empty="$(find "$out/artifacts" -maxdepth 1 -type f -name '*.raw.json' -size 0c 2>/dev/null | wc -l)"
  jq -n --arg artifactDir "$out" --arg stdout "$runner_stdout" --arg stderr "$runner_stderr" \
    --argjson exitCode "$rc" --argjson rawTotal "$raw_total" --argjson rawNonempty "$raw_nonempty" --argjson rawEmpty "$raw_empty" \
    '{schemaVersion:1,status:"BLOCKED",mode:"agent-capability-benchmark",artifactDir:$artifactDir,externalEffects:[],runner:{exitCode:$exitCode,stdout:$stdout,stderr:$stderr},rawEvidence:{total:$rawTotal,nonempty:$rawNonempty,empty:$rawEmpty},reason:"benchmark runner did not produce a valid aggregate result; raw Gateway evidence is incomplete",nextAction:"inspect runner stderr and rerun after classifying the incomplete execution"}' >"$out/result.json"
  jq '{status,artifactDir,runner,rawEvidence,reason}' "$out/result.json"
fi
exit "$rc"
