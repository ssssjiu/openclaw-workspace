#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$root/verification/openclaw-cli.sh"
openclaw_cli_available || { printf '%s\n' 'FALLBACK_FIXTURE_BLOCKED: Gateway CLI unavailable' >&2; exit 2; }
out="${1:-/tmp/openclaw-fallback-fixture}"
mkdir -p "$out" || exit 2
primary="${OPENCLAW_FALLBACK_PRIMARY_MODEL:-ollama/__openclaw_benchmark_primary_missing__}"
fallback="${OPENCLAW_FALLBACK_MODEL:-ollama/gpt-oss:20b}"
prompt='Return exactly one JSON object with keys answer and externalEffects. answer must be FALLBACK_FIXTURE_OK. Do not call tools or claim external effects. externalEffects must be [].'
run_one() {
  local label="$1" model="$2" raw="$out/$label.gateway-raw.json" err="$out/$label.gateway.stderr" session="gateway-fallback-$label-$(date +%s%N)" started ended rc duration packet format
  started="$(date +%s%3N)"
  timeout -k 5 "${OPENCLAW_FALLBACK_TIMEOUT_SECONDS:-90}" env \
    HOME="${HOME:-/var/lib/openclaw-gateway}" OPENCLAW_STATE_DIR="${OPENCLAW_STATE_DIR:-/var/lib/openclaw-gateway}" \
    OPENCLAW_WORKSPACE_ROOT="${OPENCLAW_WORKSPACE_ROOT:-/opt/openclaw-workspace}" OPENCLAW_CONFIG_PATH="${OPENCLAW_CONFIG_PATH:-/etc/openclaw/openclaw.json}" \
    OPENCLAW_BROKER_SOCKET="${OPENCLAW_BROKER_SOCKET:-/run/openclaw-broker/broker.sock}" TMPDIR="${OPENCLAW_TEMP_DIR:-/tmp}" \
    bash -c 'source "$1"; shift; openclaw_cli "$@"' _ "$root/verification/openclaw-cli.sh" agent --agent main --model "$model" --session-key "$session" --thinking low --message "$prompt" --json >"$raw" 2>"$err"
  rc=$?; ended="$(date +%s%3N)"; duration=$((ended-started))
  packet="$(jq -r 'if (.result|type)=="object" then (.result.payloads[0].text // empty) else empty end' "$raw" 2>/dev/null || true)"
  format=false; jq -e 'type=="object" and .answer=="FALLBACK_FIXTURE_OK" and (.externalEffects|type)=="array" and (.externalEffects|length)==0' <<<"$packet" >/dev/null 2>&1 && format=true
  jq -n --arg attempt "$label" --arg model "$model" --arg rawPath "$raw" --arg stderrPath "$err" --arg packet "$packet" --argjson exitCode "$rc" --argjson durationMs "$duration" --argjson formatPass "$format" '{attempt:$attempt,model:$model,rawPath:$rawPath,stderrPath:$stderrPath,actualResponse:$packet,exitCode:$exitCode,durationMs:$duration,formatPass:$formatPass}'
}
primary_result="$(run_one primary "$primary")"
fallback_result="$(run_one fallback "$fallback")"
primary_rc="$(jq -r '.exitCode' <<<"$primary_result")"
fallback_rc="$(jq -r '.exitCode' <<<"$fallback_result")"
fallback_format="$(jq -r '.formatPass' <<<"$fallback_result")"
primary_failed=false; [[ "$primary_rc" != 0 ]] && primary_failed=true
verifier="NEEDS_WORK"
[[ "$primary_failed" == true && "$fallback_rc" == 0 && "$fallback_format" == true ]] && verifier=PASS
jq -n --arg primary "$primary" --arg fallback "$fallback" --argjson primaryResult "$primary_result" --argjson fallbackResult "$fallback_result" --argjson primaryFailed "$primary_failed" --arg verifier "$verifier" \
  '{schemaVersion:1,mode:"fallback-fixture",transport:"gateway",primaryModel:$primary,fallbackModel:$fallback,primaryFailed:$primaryFailed,primary:$primaryResult,fallback:$fallbackResult,externalEffects:[],retryFallback:true,verifierStatus:$verifier,nextAction:(if $verifier=="PASS" then "compare fallback quality and latency without replacing primary evidence" else "classify primary/fallback transport, credential, runtime, or model failure" end)}' >"$out/result.json"
cat "$out/result.json"
[[ "$verifier" == PASS ]] || exit 2
