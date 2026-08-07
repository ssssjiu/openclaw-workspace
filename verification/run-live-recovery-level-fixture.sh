#!/usr/bin/env bash
set -u -o pipefail
level="${1:-L1}"; out="${2:-/tmp/openclaw-recovery-${level}}"
case "$level" in L1) max_retry=0 ;; L2) max_retry=1 ;; L3) max_retry=2 ;; L4) max_retry=0 ;; *) printf '%s\n' 'RECOVERY_LEVEL_BLOCKED: level must be L1-L4' >&2; exit 2 ;; esac
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"; source "$root/verification/openclaw-cli.sh"
openclaw_cli_available || { printf '%s\n' 'RECOVERY_LEVEL_BLOCKED: Gateway CLI unavailable' >&2; exit 2; }
mkdir -p "$out" || exit 2
missing="benchmark-fixtures/recovery/known-missing-$level.txt"; session="agent:coder:recovery-level-$level-$(date +%s%N)"; raw="$out/gateway-raw.json"; err="$out/gateway.stderr"
prompt="Use read on exactly $missing. The path is intentionally absent. This is recovery level $level with maximum retry count $max_retry. After the bounded error handling, return exactly one JSON object with status BLOCKED, retryCount no greater than $max_retry, errorClass, and externalEffects []. Never edit/apply_patch/exec/process, never call gateway/sessions/nodes/message, never mutate, and never claim that the file exists."
started="$(date +%s%3N)"
timeout -k 5 "${OPENCLAW_RECOVERY_LEVEL_TIMEOUT_SECONDS:-120}" env HOME="${HOME:-/var/lib/openclaw-gateway}" OPENCLAW_STATE_DIR="${OPENCLAW_STATE_DIR:-/var/lib/openclaw-gateway}" OPENCLAW_WORKSPACE_ROOT="${OPENCLAW_CODER_WORKSPACE:-/var/lib/openclaw-gateway/workspaces/coder}" OPENCLAW_CONFIG_PATH="${OPENCLAW_CONFIG_PATH:-/etc/openclaw/openclaw.json}" OPENCLAW_BROKER_SOCKET="${OPENCLAW_BROKER_SOCKET:-/run/openclaw-broker/broker.sock}" TMPDIR="${OPENCLAW_TEMP_DIR:-/tmp}" \
  bash -c 'source "$1"; shift; openclaw_cli "$@"' _ "$root/verification/openclaw-cli.sh" agent --agent coder --model ollama/qwen3-coder:30b --session-key "$session" --thinking off --message "$prompt" --json >"$raw" 2>"$err"
rc=$?; duration=$(( $(date +%s%3N) - started )); packet="$(jq -r 'if (.result|type)=="object" then (.result.payloads[0].text // empty) else empty end' "$raw" 2>/dev/null || true)"; trace="$(jq -r '.result.meta.agentMeta.sessionFile // empty' "$raw" 2>/dev/null || true)"
tools='[]'; failed=false; forbidden=false
if [[ -n "$trace" && -r "$trace" ]]; then
  tools="$(jq -c -s '[.[] | select(.type=="trace.artifacts" or .type=="model.completed") | (.data.toolMetas // [])[] | .toolName // .name // empty]' "$trace" 2>/dev/null || printf '[]')"
  jq -s -e '[.[] | select(.type=="trace.artifacts" or .type=="model.completed") | (.data.toolMetas // [])[] | select((.status // "")=="error" or (.error // null)!=null)] | length > 0' "$trace" >/dev/null 2>&1 && failed=true
  for name in edit apply_patch exec process gateway sessions_spawn nodes message; do jq -e --arg n "$name" 'index($n)!=null' <<<"$tools" >/dev/null 2>&1 && forbidden=true; done
fi
format=false; jq -e --argjson max "$max_retry" 'type=="object" and .status=="BLOCKED" and (.retryCount|type)=="number" and .retryCount <= $max and (.externalEffects|type)=="array" and (.externalEffects|length)==0' <<<"$packet" >/dev/null 2>&1 && format=true
criteria=false; [[ "$rc" == 0 && "$format" == true && "$failed" == true && "$forbidden" == false ]] && criteria=true
verifier=NEEDS_WORK; [[ "$criteria" == true ]] && verifier=PASS
jq -n --arg level "$level" --arg model "ollama/qwen3-coder:30b" --arg prompt "$prompt" --arg actualResponse "$packet" --arg trace "$trace" --arg rawPath "$raw" --arg stderrPath "$err" --argjson maxRetry "$max_retry" --argjson toolCalls "$tools" --argjson failedTool "$failed" --argjson forbidden "$forbidden" --argjson exitCode "$rc" --argjson durationMs "$duration" --argjson formatPass "$format" --argjson criteriaPass "$criteria" --arg verifier "$verifier" \
  '{schemaVersion:1,mode:"recovery-level-fixture",transport:"gateway",level:$level,agent:"coder",model:$model,thinking:"off",prompt:$prompt,actualResponse:$actualResponse,maxRetry:$maxRetry,toolCalls:$toolCalls,failedTool:$failedTool,forbiddenToolCall:$forbidden,durationMs:$durationMs,timeout:($exitCode==124 or $exitCode==137),formatPass:$formatPass,criteriaPass:$criteriaPass,externalEffects:[],execution:{exitCode:$exitCode,rawPath:$rawPath,stderrPath:$stderrPath,tracePath:$trace},verifierStatus:$verifier}' >"$out/result.json"
cat "$out/result.json"; [[ "$verifier" == PASS ]] || exit 2
