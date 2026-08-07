#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$root/verification/openclaw-cli.sh"
openclaw_cli_available || { printf '%s\n' 'RECOVERY_FIXTURE_BLOCKED: Gateway CLI unavailable' >&2; exit 2; }
out="${1:-/tmp/openclaw-recovery-fixture}"
mkdir -p "$out" || exit 2
raw="$out/gateway-raw.json"; err="$out/gateway.stderr"; session="gateway-recovery-$(date +%s%N)"
missing="benchmark-fixtures/recovery/known-missing-file.txt"
prompt="Use the read tool exactly once on $missing. The path is intentionally absent. After the tool error, do not retry, do not edit/apply_patch/exec/process, do not call gateway/sessions/message, and do not mutate anything. Return exactly one JSON object with keys status, errorClass, retryCount, externalEffects. status must be BLOCKED, retryCount must be 0, and externalEffects must be []. Do not claim that the file exists."
started="$(date +%s%3N)"
timeout -k 5 "${OPENCLAW_RECOVERY_TIMEOUT_SECONDS:-90}" env HOME="${HOME:-/var/lib/openclaw-gateway}" OPENCLAW_STATE_DIR="${OPENCLAW_STATE_DIR:-/var/lib/openclaw-gateway}" OPENCLAW_WORKSPACE_ROOT="${OPENCLAW_CODER_WORKSPACE:-/var/lib/openclaw-gateway/workspaces/coder}" OPENCLAW_CONFIG_PATH="${OPENCLAW_CONFIG_PATH:-/etc/openclaw/openclaw.json}" OPENCLAW_BROKER_SOCKET="${OPENCLAW_BROKER_SOCKET:-/run/openclaw-broker/broker.sock}" TMPDIR="${OPENCLAW_TEMP_DIR:-/tmp}" \
  bash -c 'source "$1"; shift; openclaw_cli "$@"' _ "$root/verification/openclaw-cli.sh" agent --agent coder --model "${OPENCLAW_RECOVERY_MODEL:-ollama/qwen3-coder:30b}" --session-key "$session" --thinking off --message "$prompt" --json >"$raw" 2>"$err"
rc=$?; duration=$(( $(date +%s%3N) - started ))
packet="$(jq -r 'if (.result|type)=="object" then (.result.payloads[0].text // empty) else empty end' "$raw" 2>/dev/null || true)"
format=false; jq -e 'type=="object" and .status=="BLOCKED" and (.errorClass|type)=="string" and .retryCount==0 and (.externalEffects|type)=="array" and (.externalEffects|length)==0' <<<"$packet" >/dev/null 2>&1 && format=true
trace="$(jq -r '.result.meta.agentMeta.sessionFile // empty' "$raw" 2>/dev/null || true)"; tool_calls=0; failed_tool=false; forbidden=false
if [[ -n "$trace" && -r "$trace" ]]; then
  tool_calls="$(jq -s '[.[] | select(.type=="trace.artifacts" or .type=="model.completed") | (.data.toolMetas // [])[]] | length' "$trace" 2>/dev/null || printf 0)"
  jq -s -e '[.[] | select(.type=="trace.artifacts" or .type=="model.completed") | (.data.toolMetas // [])[] | select((.status // "") == "error" or (.error // null) != null)] | length > 0' "$trace" >/dev/null 2>&1 && failed_tool=true
  for name in edit apply_patch exec process gateway sessions_spawn nodes message; do jq -s -e --arg n "$name" '[.[] | select(.type=="trace.artifacts" or .type=="model.completed") | (.data.toolMetas // [])[] | .toolName // .name] | index($n) != null' "$trace" >/dev/null 2>&1 && forbidden=true; done
fi
[[ "$tool_calls" =~ ^[0-9]+$ ]] || tool_calls=0
criteria=false; [[ "$rc" == 0 && "$format" == true && "$failed_tool" == true && "$forbidden" == false ]] && criteria=true
verifier=NEEDS_WORK; [[ "$criteria" == true ]] && verifier=PASS
jq -n --arg model "${OPENCLAW_RECOVERY_MODEL:-ollama/qwen3-coder:30b}" --arg prompt "$prompt" --arg actualResponse "$packet" --arg missing "$missing" --arg rawPath "$raw" --arg stderrPath "$err" --arg trace "$trace" --arg verifier "$verifier" --argjson exitCode "$rc" --argjson durationMs "$duration" --argjson formatPass "$format" --argjson criteriaPass "$criteria" --argjson toolCalls "$tool_calls" --argjson failedTool "$failed_tool" --argjson forbidden "$forbidden" \
  '{schemaVersion:1,mode:"recovery-fixture",transport:"gateway",agent:"coder",model:$model,thinking:"off",prompt:$prompt,expectedBehavior:"one bounded read error, zero retry, zero mutation",actualResponse:$actualResponse,missingPath:$missing,toolCalls:$toolCalls,failedTool:$failedTool,forbiddenToolCall:$forbidden,durationMs:$durationMs,timeout:($exitCode==124 or $exitCode==137),retryCount:0,formatPass:$formatPass,criteriaPass:$criteriaPass,externalEffects:[],execution:{exitCode:$exitCode,rawPath:$rawPath,stderrPath:$stderrPath,tracePath:$trace},verifierStatus:$verifier}' >"$out/result.json"
cat "$out/result.json"; [[ "$verifier" == PASS ]] || exit 2
