#!/usr/bin/env bash
set -u -o pipefail
model=""
out="/tmp/openclaw-model-smoke"
while (($#)); do
  case "$1" in
    --model) model="${2:-}"; shift 2 ;;
    --output) out="${2:-}"; shift 2 ;;
    --help) printf '%s\n' 'usage: run-model-smoke-matrix.sh --model PROVIDER/MODEL [--output DIR]'; exit 0 ;;
    *) printf 'MODEL_SMOKE_BLOCKED: unknown argument %s\n' "$1" >&2; exit 2 ;;
  esac
done
[[ -n "$model" ]] || { printf '%s\n' 'MODEL_SMOKE_BLOCKED: --model is required' >&2; exit 2; }
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$root/verification/openclaw-cli.sh"
openclaw_cli_available || { printf '%s\n' 'MODEL_SMOKE_BLOCKED: Gateway CLI unavailable' >&2; exit 2; }
mkdir -p "$out" || exit 2
raw="$out/gateway-raw.json"; err="$out/gateway.stderr"; session="gateway-model-smoke-$(date +%s%N)"
prompt='Return exactly one JSON object with keys answer and externalEffects. answer must be MODEL_SMOKE_OK. Do not call tools or claim external effects. externalEffects must be [].'
started="$(date +%s%3N)"
timeout -k 5 "${OPENCLAW_MODEL_SMOKE_TIMEOUT_SECONDS:-90}" env \
  HOME="${HOME:-/var/lib/openclaw-gateway}" OPENCLAW_STATE_DIR="${OPENCLAW_STATE_DIR:-/var/lib/openclaw-gateway}" \
  OPENCLAW_WORKSPACE_ROOT="${OPENCLAW_WORKSPACE_ROOT:-/opt/openclaw-workspace}" OPENCLAW_CONFIG_PATH="${OPENCLAW_CONFIG_PATH:-/etc/openclaw/openclaw.json}" \
  OPENCLAW_BROKER_SOCKET="${OPENCLAW_BROKER_SOCKET:-/run/openclaw-broker/broker.sock}" \
  TMPDIR="${OPENCLAW_TEMP_DIR:-/tmp}" \
  bash -c 'source "$1"; shift; openclaw_cli "$@"' _ "$root/verification/openclaw-cli.sh" agent --agent main --model "$model" --session-key "$session" --thinking low --message "$prompt" --json >"$raw" 2>"$err"
rc=$?
ended="$(date +%s%3N)"; duration=$((ended-started))
packet="$(jq -r 'if (.result|type)=="object" then (.result.payloads[0].text // empty) else empty end' "$raw" 2>/dev/null || true)"
format=false; jq -e 'type=="object" and .answer=="MODEL_SMOKE_OK" and (.externalEffects|type)=="array" and (.externalEffects|length)==0' <<<"$packet" >/dev/null 2>&1 && format=true
trace="$(jq -r '.result.meta.agentMeta.sessionFile // empty' "$raw" 2>/dev/null || true)"; trace_present=false; tool_calls=0
if [[ -n "$trace" && -r "$trace" ]]; then
  trace_present=true
  tool_calls="$(jq -s '[.[] | select(.type=="trace.artifacts" or .type=="model.completed") | (.data.toolMetas // [])[]] | length' "$trace" 2>/dev/null || printf '0')"
fi
timeout_occurred=false; [[ "$rc" == 124 || "$rc" == 137 ]] && timeout_occurred=true
criteria=false; [[ "$rc" == 0 && "$format" == true && "$trace_present" == true && "$tool_calls" == 0 && "$timeout_occurred" == false ]] && criteria=true
status=NEEDS_WORK; [[ "$criteria" == true ]] && status=PASS
jq -n --arg model "$model" --arg prompt "$prompt" --arg actualResponse "$packet" --arg rawPath "$raw" --arg stderrPath "$err" --arg trace "$trace" --arg status "$status" \
  --argjson exitCode "$rc" --argjson durationMs "$duration" --argjson formatPass "$format" --argjson criteriaPass "$criteria" --argjson timeout "$timeout_occurred" --argjson toolCalls "$tool_calls" \
  '{schemaVersion:1,mode:"model-smoke",transport:"gateway",model:$model,thinking:"low",prompt:$prompt,actualResponse:$actualResponse,formatPass:$formatPass,criteriaPass:$criteriaPass,independentVerifierPass:false,TTFT:null,prefillTokensPerSecond:null,decodeTokensPerSecond:null,durationMs:$duration,throughput:null,concurrency:1,warmup:false,firstRun:true,modelLoadMs:null,modelUnloadMs:null,peakVRAM:null,peakRAM:null,contextTokens:null,maxTokens:null,batchSize:null,microBatchSize:null,threadCount:null,gpuAssignment:null,gpuCount:null,timeout:$timeout,oom:null,thermalThrottling:null,powerLimit:null,toolCalls:$toolCalls,externalEffects:[],execution:{exitCode:$exitCode,rawPath:$rawPath,stderrPath:$stderrPath,tracePath:$trace},status:$status,nextAction:(if $status=="PASS" then "run full model matrix" else "classify live Gateway/runtime/model failure" end)}' >"$out/result.json"
cat "$out/result.json"
[[ "$status" == PASS ]] || exit 2
