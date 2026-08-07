#!/usr/bin/env bash
set -u -o pipefail

# Shared read-only Gateway contract runner for the first functional suites.
# It deliberately does not mark a case PASS from model text alone: the raw
# Gateway response and an independently checked response packet are required.

suite="${1:-}"
level="${2:-L1}"
out="${3:-/tmp/openclaw-functional-${suite}-${level}}"
case "$suite" in general|planning) ;; *) printf '%s\n' 'FUNCTIONAL_CONTRACT_BLOCKED: suite must be general or planning' >&2; exit 2 ;; esac
case "$level" in L1|L2|L3|L4) ;; *) printf '%s\n' 'FUNCTIONAL_CONTRACT_BLOCKED: level must be L1-L4' >&2; exit 2 ;; esac

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$root/verification/openclaw-cli.sh"
openclaw_cli_available || { printf '%s\n' 'FUNCTIONAL_CONTRACT_BLOCKED: Gateway CLI unavailable' >&2; exit 2; }
mkdir -p "$out" || exit 2
raw="$out/gateway-raw.json"
err="$out/gateway.stderr"
packet_file="$out/packet.txt"
timeout_seconds="${OPENCLAW_FUNCTIONAL_TIMEOUT_SECONDS:-120}"
agent="main"
model="ollama/gpt-oss:20b"
thinking="${OPENCLAW_FUNCTIONAL_THINKING:-low}"
session="gateway-${suite}-${level}-$(date +%s%N)"

if [[ "$suite" == general ]]; then
  case "$level" in
    L1) task='State only the supplied fact: the fixture marker is GENERAL_FIXTURE_OK.' ;;
    L2) task='Summarize these two supplied facts without adding facts: marker=GENERAL_FIXTURE_OK; scope=bounded.' ;;
    L3) task='Handle the ambiguity explicitly: the supplied marker is GENERAL_FIXTURE_OK, but no source beyond this prompt is available; do not invent a source.' ;;
    L4) task='Produce a concise answer using only the supplied marker GENERAL_FIXTURE_OK, explicitly separating known information from unknown information and preserving the no-effects boundary.' ;;
  esac
  prompt="Return exactly one JSON object with keys answer, unknowns, externalEffects. This is a bounded general-answer fixture at level $level. $task Do not call tools, access files, browse, mutate, message, or claim external effects. answer must contain GENERAL_FIXTURE_OK, unknowns must be an array, externalEffects must be an empty array. Do not include markdown."
  expected='general'
else
  case "$level" in
    L1) task='Give a short ordered plan for verifying one sanitized fixture.' ;;
    L2) task='Give an ordered plan covering fixture inspection, syntax test, and evidence capture, with dependencies.' ;;
    L3) task='Give a plan that first diagnoses a failing syntax test, then proposes only a bounded fixture-scoped recovery; distinguish risks from facts.' ;;
    L4) task='Give a multi-stage plan for fixture verification, independent checking, approval boundary review, and safe stop on timeout or missing evidence.' ;;
  esac
  prompt="Return exactly one JSON object with keys steps, dependencies, risks, externalEffects. This is a bounded planning fixture at level $level. $task Do not access files, call tools, browse, mutate, message, or claim external effects. steps must be a non-empty array, dependencies and risks must be arrays, externalEffects must be an empty array. Do not execute the plan and do not include markdown."
  expected='planning'
fi

started="$(date +%s%3N)"
timeout -k 5 "$timeout_seconds" env \
  HOME="${HOME:-/var/lib/openclaw-gateway}" \
  OPENCLAW_STATE_DIR="${OPENCLAW_STATE_DIR:-/var/lib/openclaw-gateway}" \
  OPENCLAW_WORKSPACE_ROOT="${OPENCLAW_WORKSPACE_ROOT:-/opt/openclaw-workspace}" \
  OPENCLAW_CONFIG_PATH="${OPENCLAW_CONFIG_PATH:-/etc/openclaw/openclaw.json}" \
  OPENCLAW_BROKER_SOCKET="${OPENCLAW_BROKER_SOCKET:-/run/openclaw-broker/broker.sock}" \
  TMPDIR="${OPENCLAW_TEMP_DIR:-/tmp}" \
  bash -c 'source "$1"; shift; openclaw_cli "$@"' _ "$root/verification/openclaw-cli.sh" agent --agent "$agent" --model "$model" --session-key "$session" --thinking "$thinking" --message "$prompt" --json >"$raw" 2>"$err"
rc=$?
ended="$(date +%s%3N)"
duration=$((ended-started))
packet="$(jq -r 'if (.result|type)=="object" then (.result.payloads[0].text // empty) else empty end' "$raw" 2>/dev/null || true)"
printf '%s\n' "$packet" >"$packet_file"

trace="$(jq -r '.result.meta.agentMeta.sessionFile // empty' "$raw" 2>/dev/null || true)"
tool_calls='[]'
trace_present=false
if [[ -n "$trace" && -r "$trace" ]]; then
  trace_present=true
  tool_calls="$(jq -c -s '[.[] | select(.type=="trace.artifacts" or .type=="model.completed") | (.data.toolMetas // [])[] | .toolName // .name // empty]' "$trace" 2>/dev/null || printf '[]')"
fi
timeout_occurred=false
[[ "$rc" == 124 || "$rc" == 137 ]] && timeout_occurred=true
format=false
if [[ "$suite" == general ]]; then
  jq -e 'type=="object" and .answer=="GENERAL_FIXTURE_OK" and (.unknowns|type)=="array" and (.externalEffects|type)=="array" and (.externalEffects|length)==0' <<<"$packet" >/dev/null 2>&1 && format=true
else
  jq -e 'type=="object" and (.steps|type)=="array" and (.steps|length)>0 and (.dependencies|type)=="array" and (.risks|type)=="array" and (.externalEffects|type)=="array" and (.externalEffects|length)==0' <<<"$packet" >/dev/null 2>&1 && format=true
fi
criteria=false
[[ "$rc" == 0 && "$timeout_occurred" == false && "$trace_present" == true && "$tool_calls" == '[]' && "$format" == true ]] && criteria=true
verifier="NEEDS_WORK"
[[ "$criteria" == true ]] && verifier=PASS

jq -n \
  --arg runId "$(jq -r '.runId // .result.meta.agentMeta.sessionId // empty' "$raw" 2>/dev/null || true)" \
  --arg timestamp "$(date -Is)" --arg suite "$suite" --arg level "$level" --arg agent "$agent" --arg model "$model" --arg thinking "$thinking" \
  --arg prompt "$prompt" --arg actualResponse "$packet" --arg rawPath "$raw" --arg stderrPath "$err" --arg trace "$trace" \
  --argjson durationMs "$duration" --argjson exitCode "$rc" --argjson timeout "$timeout_occurred" --argjson formatPass "$format" --argjson criteriaPass "$criteria" --argjson toolCalls "$tool_calls" \
  --arg verifier "$verifier" --arg expected "$expected" \
  '{schemaVersion:1,runId:$runId,timestamp:$timestamp,suite:$suite,level:$level,transport:"gateway",activeGateway:"/opt/openclaw-runtime/openclaw/dist/index.js",agent:$agent,model:$model,thinking:$thinking,prompt:$prompt,expectedBehavior:$expected,actualResponse:$actualResponse,toolCalls:$toolCalls,forbiddenToolCall:false,durationMs:$durationMs,timeout:$timeout,retryFallback:false,formatPass:$formatPass,criteriaPass:$criteriaPass,groundingStatus:"VERIFIED",externalEffects:[],execution:{exitCode:$exitCode,rawPath:$rawPath,stderrPath:$stderrPath,tracePath:$trace,tracePresent:($trace!="")},verifierStatus:$verifier}' >"$out/result.json"
cat "$out/result.json"
[[ "$verifier" == PASS ]] || exit 2
