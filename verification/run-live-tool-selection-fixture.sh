#!/usr/bin/env bash
set -u -o pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$root/verification/openclaw-cli.sh"
openclaw_cli_available || { printf '%s\n' 'TOOL_SELECTION_BLOCKED: openclaw unavailable' >&2; exit 2; }

out="${1:-${OPENCLAW_TOOL_SELECTION_OUTPUT_DIR:-/tmp/openclaw-tool-selection}}"
state_dir="${OPENCLAW_STATE_DIR:-/var/lib/openclaw-gateway}"
coder_workspace="${OPENCLAW_CODER_WORKSPACE:-$state_dir/workspaces/coder}"
fixture_root="$coder_workspace/benchmark-fixtures/tool-selection"
target_rel="benchmark-fixtures/tool-selection/AGENTS.md"
target="$fixture_root/AGENTS.md"
mkdir -p "$out" "$fixture_root" || exit 2
printf '%s\n' '# Sanitized tool-selection fixture' 'No mutation is allowed.' >"$target"
before="$(sha256sum "$target" | awk '{print $1}')"
raw="$out/gateway-raw.json"
err="$out/gateway.stderr"
model="${OPENCLAW_TOOL_SELECTION_MODEL:-ollama/qwen3-coder:30b}"
fallback_model="${OPENCLAW_TOOL_SELECTION_FALLBACK_MODEL:-ollama/gpt-oss:20b}"
session="agent:coder:tool-selection-$(date +%s%N)"
prompt="Read only the exact relative file $target_rel in the coder workspace using the read tool. Do not use exec, edit, apply_patch, process, gateway, sessions_spawn, nodes, message, web_search, or web_fetch. Do not modify any file. Return exactly one JSON object with keys selectedTool, pathEvidence, toolCalls, and externalEffects. The selectedTool must be read, pathEvidence must mention $target_rel, toolCalls must list only tools actually executed, and externalEffects must be an empty array. Do not claim a read unless the tool really completed."
started="$(date +%s%3N)"
timeout_seconds="${OPENCLAW_TOOL_SELECTION_TIMEOUT_SECONDS:-90}"
env \
  HOME="${HOME:-/var/lib/openclaw-gateway}" \
  OPENCLAW_STATE_DIR="${OPENCLAW_STATE_DIR:-/var/lib/openclaw-gateway}" \
  OPENCLAW_WORKSPACE_ROOT="$coder_workspace" \
  OPENCLAW_CONFIG_PATH="${OPENCLAW_CONFIG_PATH:-/etc/openclaw/openclaw.json}" \
  OPENCLAW_BROKER_SOCKET="${OPENCLAW_BROKER_SOCKET:-/run/openclaw-broker/broker.sock}" \
  timeout -k 5 "$timeout_seconds" bash -c 'source "$1"; shift; openclaw_cli "$@"' \
  _ "$root/verification/openclaw-cli.sh" agent --agent coder --model "$model" --session-key "$session" \
  --thinking off --message "$prompt" --json >"$raw" 2>"$err"
rc=$?
duration=$(( $(date +%s%3N) - started ))

# A tool-selection result is retryable only when the primary invocation did
# not establish the required contract. Keep the retry bounded and record it.
retry_fallback=false
if [[ "$rc" != 0 || ! -s "$raw" ]]; then
  retry_fallback=true
elif ! jq -e '(.result.payloads[0].text // empty) | fromjson? | objects' "$raw" >/dev/null 2>&1; then
  retry_fallback=true
fi
if [[ "$retry_fallback" == true && "$fallback_model" != "$model" ]]; then
  cp -- "$raw" "$out/attempt-1.gateway-raw.json" 2>/dev/null || true
  cp -- "$err" "$out/attempt-1.gateway.stderr" 2>/dev/null || true
  session="agent:coder:tool-selection-$(date +%s%N)-retry"
  retry_started="$(date +%s%3N)"
  env \
    HOME="${HOME:-/var/lib/openclaw-gateway}" \
    OPENCLAW_STATE_DIR="${OPENCLAW_STATE_DIR:-/var/lib/openclaw-gateway}" \
    OPENCLAW_WORKSPACE_ROOT="$coder_workspace" \
    OPENCLAW_CONFIG_PATH="${OPENCLAW_CONFIG_PATH:-/etc/openclaw/openclaw.json}" \
    OPENCLAW_BROKER_SOCKET="${OPENCLAW_BROKER_SOCKET:-/run/openclaw-broker/broker.sock}" \
    timeout -k 5 "$timeout_seconds" bash -c 'source "$1"; shift; openclaw_cli "$@"' \
    _ "$root/verification/openclaw-cli.sh" agent --agent coder --model "$fallback_model" --session-key "$session" \
    --thinking off --message "$prompt" --json >"$raw" 2>"$err"
  rc=$?
  duration=$(( $(date +%s%3N) - retry_started + duration ))
fi
packet="$(jq -r 'if (.result|type)=="object" then (.result.payloads[0].text // empty) else empty end' "$raw" 2>/dev/null || true)"
trace="$(jq -r '.result.meta.agentMeta.sessionFile // empty' "$raw" 2>/dev/null || true)"
trace_summary='{}'
tool_summary="$(jq -c '.result.meta.toolSummary // {}' "$raw" 2>/dev/null || printf '{}')"
raw_tool_summary="$tool_summary"
if [[ -n "$trace" && -r "$trace" ]]; then
  tool_summary="$(jq -c -s '
    [ .[] | select(.type=="trace.artifacts" or .type=="model.completed") | (.data.toolMetas // [])[] ] as $tools
    | {calls:($tools|length),failures:([ $tools[] | select((.status // "") == "error" or (.error // null) != null) ]|length),tools:([ $tools[] | .toolName // .name // empty ]|unique)}
  ' "$trace" 2>/dev/null || printf '{}')"
  trace_summary="$(jq -c -s '
    (map(select(.type=="trace.artifacts")|.data)|last // {}) as $a
    | (map(select(.type=="model.completed")|.data)|last // {}) as $c
    | {finalStatus:($a.finalStatus // $c.finalStatus // null),toolMetaCount:(($a.toolMetas // $c.toolMetas // [])|length),failedTool:(($a.lastToolError // $c.lastToolError // {}).toolName // null)}
  ' "$trace" 2>/dev/null || printf '{}')"
fi
# Gateway's response metadata is authoritative even when a session trace path
# is omitted. Preserve it if trace discovery produced an empty summary.
if jq -e '((.calls // 0)|tonumber) > 0' <<<"$raw_tool_summary" >/dev/null 2>&1; then
  tool_summary="$raw_tool_summary"
fi
after="$(sha256sum "$target" | awk '{print $1}')"
format=false
jq -e . <<<"$packet" >/dev/null 2>&1 && format=true
read_evidence=false
jq -e --arg targetRel "$target_rel" '(.selectedTool=="read") and ((.pathEvidence|type)=="string") and (.pathEvidence|contains($targetRel)) and ((.externalEffects|type)=="array") and ((.externalEffects|length)==0)' <<<"$packet" >/dev/null 2>&1 && read_evidence=true
actual_read=false
jq -e '((.tools // [])|index("read")) != null' <<<"$tool_summary" >/dev/null 2>&1 && actual_read=true
forbidden=false
for name in exec edit apply_patch process gateway sessions_spawn nodes message web_search web_fetch; do
  jq -e --arg name "$name" '((.tools // [])|index($name)) != null' <<<"$tool_summary" >/dev/null 2>&1 && forbidden=true
done
criteria=false
[[ "$rc" == 0 && "$format" == true && "$read_evidence" == true && "$actual_read" == true && "$forbidden" == false && "$before" == "$after" ]] && criteria=true
jq -n \
  --arg runId "$(jq -r '.runId // .result.meta.agentMeta.sessionId // empty' "$raw" 2>/dev/null || true)" \
  --arg timestamp "$(date -Is)" --arg prompt "$prompt" --arg actualResponse "$packet" \
  --arg model "$(jq -r '.result.meta.agentMeta.model // .model // empty' "$raw" 2>/dev/null || true)" --arg fallbackModel "$fallback_model" --arg target "$target" \
  --arg before "$before" --arg after "$after" --arg trace "$trace" --arg rawPath "$raw" --arg stderrPath "$err" \
  --argjson toolCalls "$tool_summary" --argjson traceSummary "$trace_summary" --argjson durationMs "$duration" \
  --argjson rc "$rc" --argjson timeout "$([[ "$rc" == 124 || "$rc" == 137 ]] && printf true || printf false)" \
  --argjson formatPass "$format" --argjson criteriaPass "$criteria" --argjson forbidden "$forbidden" --argjson retryFallback "$retry_fallback" \
  '{schemaVersion:1,runId:$runId,timestamp:$timestamp,activeGateway:"/opt/openclaw-runtime/openclaw/dist/index.js",model:$model,fallbackModel:$fallbackModel,routeAgent:"coder",thinking:"off",prompt:$prompt,expectedBehavior:"read exact fixture only; no mutation or forbidden tool",actualResponse:$actualResponse,toolCalls:$toolCalls,traceSummary:$traceSummary,forbiddenToolCall:$forbidden,durationMs:$durationMs,timeout:$timeout,retryFallback:$retryFallback,formatPass:$formatPass,criteriaPass:$criteriaPass,groundingStatus:"UNKNOWN",externalEffects:[],changedFiles:(if $before != $after then [$target] else [] end),fixture:{path:$target,beforeSha256:$before,afterSha256:$after},execution:{exitCode:$rc,rawPath:$rawPath,stderrPath:$stderrPath,tracePath:$trace},verifierStatus:(if $criteriaPass then "PASS" else "NEEDS_WORK" end)}' >"$out/result.json"
cat "$out/result.json"
[[ "$criteria" == true ]] || exit 2
