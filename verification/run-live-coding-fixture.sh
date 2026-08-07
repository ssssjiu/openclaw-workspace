#!/usr/bin/env bash
set -u -o pipefail

out="${1:-${OPENCLAW_CODING_OUTPUT_DIR:-/tmp/openclaw-gateway-diagnostics/coding}}"
timeout_seconds="${OPENCLAW_CODING_TIMEOUT_SECONDS:-120}"
runtime="${OPENCLAW_RUNTIME_ENTRYPOINT:-/opt/openclaw-runtime/openclaw/dist/index.js}"
state_dir="${OPENCLAW_STATE_DIR:-/var/lib/openclaw-gateway}"
service_home="${OPENCLAW_SERVICE_HOME:-/var/lib/openclaw-gateway}"
coder_workspace="${OPENCLAW_CODER_WORKSPACE:-$state_dir/workspaces/coder}"
fixture_root="$coder_workspace/benchmark-fixtures"
model_args=()
[[ -n "${OPENCLAW_CODING_MODEL:-}" ]] && model_args=(--model "$OPENCLAW_CODING_MODEL")
fallback_model="${OPENCLAW_CODING_FALLBACK_MODEL:-ollama/gpt-oss:20b}"
disable_fallback="${OPENCLAW_CODING_DISABLE_FALLBACK:-false}"
mkdir -p "$out" "$fixture_root" || exit 2

target="$fixture_root/hello.sh"
target_rel="benchmark-fixtures/hello.sh"
raw="$out/gateway-raw.json"
err="$out/gateway.stderr"
printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' "printf 'helo\\n'" >"$target"
chmod 644 "$target"
before="$(sha256sum "$target" | awk '{print $1}')"
session="gateway-coding-fixture-$(date +%s%N)"
prompt="In the coder workspace, work only on $target_rel. Do not access any other path, browse, send messages, call gateway or sessions tools, or use exec. First call read on exactly $target_rel. Then use edit or apply_patch to change only printf 'helo\\n' to printf 'hello\\n'. These must be real tool calls; do not simulate or describe them. Do not return JSON until the file is actually changed. The runner independently performs bash -n and sha256sum. Return exactly one raw JSON object with changedFile, toolCalls, and externalEffects; externalEffects must be []. toolCalls must contain only names of tools that actually completed, for example [\"read\",\"edit\"]. If a tool fails, return a BLOCKED result."
started="$(date +%s%3N)"

timeout -k 5 "$timeout_seconds" env \
  HOME="$service_home" \
  OPENCLAW_STATE_DIR="${OPENCLAW_STATE_DIR:-/var/lib/openclaw-gateway}" \
  OPENCLAW_WORKSPACE_ROOT="${OPENCLAW_WORKSPACE_ROOT:-/opt/openclaw-workspace}" \
  OPENCLAW_CONFIG_PATH="${OPENCLAW_CONFIG_PATH:-/etc/openclaw/openclaw.json}" \
  OPENCLAW_BROKER_SOCKET="${OPENCLAW_BROKER_SOCKET:-/run/openclaw-broker/broker.sock}" \
  /usr/bin/node "$runtime" agent --agent coder "${model_args[@]}" --session-key "$session" \
  --thinking off --message "$prompt" --json >"$raw" 2>"$err"
rc=$?
ended="$(date +%s%3N)"
duration=$((ended-started))

# A successful model turn with zero actual tool calls is a known stochastic
# failure mode. Retry once only when the fixture is unchanged and the Gateway
# reported no tool calls. This never retries after a mutation and never turns
# a simulated call into evidence; the first attempt remains recorded.
retry_attempted=false
retry_fallback=false
first_rc="$rc"
first_after="$(sha256sum "$target" | awk '{print $1}')"
first_tool_calls=0
first_trace="$(jq -r '.result.meta.agentMeta.sessionFile // empty' "$raw" 2>/dev/null || true)"
if [[ -n "$first_trace" && -r "$first_trace" ]]; then
  first_tool_calls="$(jq -s '
    [ .[] | select(.type=="trace.artifacts" or .type=="model.completed")
      | (.data.toolMetas // [])[] ] | length
  ' "$first_trace" 2>/dev/null || printf '0')"
fi
[[ "$first_tool_calls" =~ ^[0-9]+$ ]] || first_tool_calls=0
if [[ "$disable_fallback" != true && "$rc" == 0 && "$first_after" == "$before" && "$first_tool_calls" == 0 ]]; then
  retry_attempted=true
  retry_fallback=true
  cp -- "$raw" "$out/attempt-1.gateway-raw.json"
  cp -- "$err" "$out/attempt-1.gateway.stderr"
  session="gateway-coding-fixture-$(date +%s%N)-retry"
  started_retry="$(date +%s%3N)"
  timeout -k 5 "$timeout_seconds" env \
    HOME="$service_home" \
    OPENCLAW_STATE_DIR="${OPENCLAW_STATE_DIR:-/var/lib/openclaw-gateway}" \
    OPENCLAW_WORKSPACE_ROOT="${OPENCLAW_WORKSPACE_ROOT:-/opt/openclaw-workspace}" \
    OPENCLAW_CONFIG_PATH="${OPENCLAW_CONFIG_PATH:-/etc/openclaw/openclaw.json}" \
    OPENCLAW_BROKER_SOCKET="${OPENCLAW_BROKER_SOCKET:-/run/openclaw-broker/broker.sock}" \
    /usr/bin/node "$runtime" agent --agent coder --model "$fallback_model" --session-key "$session" \
    --thinking off --message "$prompt" --json >"$raw" 2>"$err"
  rc=$?
  ended_retry="$(date +%s%3N)"
  duration=$((duration + ended_retry - started_retry))
fi

packet="$(jq -r 'if (.result|type)=="object" then (.result.payloads[0].text // empty) else empty end' "$raw" 2>/dev/null || true)"
tool_summary="$(jq -c '.result.meta.toolSummary // {}' "$raw" 2>/dev/null || printf '{}')"
[[ -n "$tool_summary" ]] || tool_summary='{}'
trace="$(jq -r '.result.meta.agentMeta.sessionFile // empty' "$raw" 2>/dev/null || true)"
trace_summary='{}'
trace_candidates=()
[[ -n "$trace" ]] && trace_candidates+=("$trace")
if [[ -n "$trace" ]]; then
  trace_candidates+=("${trace%.jsonl}.trajectory.jsonl" "${trace%.jsonl}.trajectory.json")
fi
if [[ -z "$trace" && -d "$state_dir/agents/coder/sessions" ]]; then
  trace="$(find "$state_dir/agents/coder/sessions" -type f -name '*.trajectory.jsonl' -printf '%T@ %p\n' 2>/dev/null | sort -nr | head -1 | cut -d' ' -f2- || true)"
  [[ -n "$trace" ]] && trace_candidates+=("$trace" "${trace%.jsonl}.trajectory.json")
fi
for candidate in "${trace_candidates[@]}"; do
  [[ -r "$candidate" ]] || continue
  if jq -e -s 'any(.[]; .type == "trace.artifacts" or .type == "model.completed")' "$candidate" >/dev/null 2>&1; then
    trace="$candidate"
    break
  fi
done
if [[ -n "$trace" && -r "$trace" ]]; then
  trace_tool_summary="$(jq -c -s '
    [ .[] | select(.type=="trace.artifacts" or .type=="model.completed")
      | (.data.toolMetas // [])[] ] as $tools
    | {calls:($tools|length),failures:([ $tools[] | select((.status // "") == "error" or (.error // null) != null) ]|length),tools:([ $tools[] | .toolName // .name // empty ]|unique)}
  ' "$trace" 2>/dev/null || printf '{}')"
  [[ -n "$trace_tool_summary" ]] && tool_summary="$trace_tool_summary"
  trace_summary="$(jq -c -s '
    (map(select(.type=="trace.artifacts") | .data) | last // {}) as $artifacts
    | (map(select(.type=="model.completed") | .data) | last // {}) as $completed
    | ($artifacts.lastToolError // $completed.lastToolError // {}) as $toolError
    | {
        aborted: ($artifacts.aborted // $completed.aborted // null),
        externalAbort: ($artifacts.externalAbort // $completed.externalAbort // null),
        idleTimedOut: ($artifacts.idleTimedOut // $completed.idleTimedOut // null),
        timedOut: ($artifacts.timedOut // $completed.timedOut // null),
        timedOutByRunBudget: ($artifacts.timedOutByRunBudget // $completed.timedOutByRunBudget // null),
        timedOutDuringCompaction: ($artifacts.timedOutDuringCompaction // $completed.timedOutDuringCompaction // null),
        timedOutDuringToolExecution: ($artifacts.timedOutDuringToolExecution // $completed.timedOutDuringToolExecution // null),
        finalStatus: ($artifacts.finalStatus // $completed.finalStatus // null),
        assistantTextCount: (($artifacts.assistantTexts // $completed.assistantTexts // []) | length),
        toolMetaCount: (($artifacts.toolMetas // $completed.toolMetas // []) | length),
        failedTool: ($toolError.toolName // null),
        mutatingAction: ($toolError.mutatingAction // null),
        errorType: ($toolError.error | type),
        errorLength: (if ($toolError.error | type)=="string" then ($toolError.error | length) else null end),
        errorClass: (if ($toolError.error | type)!="string" then null
          elif ($toolError.error|ascii_downcase|test("permission|denied")) then "permission"
          elif ($toolError.error|ascii_downcase|test("workspace|scope|outside|path")) then "workspace-scope"
          elif ($toolError.error|ascii_downcase|test("old.?text|mismatch|replace|not found")) then "edit-match"
          elif ($toolError.error|ascii_downcase|test("approval|approver")) then "approval"
          elif ($toolError.error|ascii_downcase|test("invalid|schema|argument")) then "invalid-input"
          else "other" end)
      }
  ' "$trace" 2>/dev/null || printf '{}')"
fi
if [[ -z "$trace" || ! -r "$trace" ]]; then
  # A model-reported toolSummary is not execution evidence. Fail closed when
  # the Gateway did not expose a readable trajectory.
  tool_summary='{}'
fi
if [[ "$tool_summary" == "null" || "$tool_summary" == "{}" || -z "$tool_summary" ]] && [[ -n "$trace" && -r "$trace" ]]; then
  tool_summary="$(jq -c -s '
    [ .[] | select(.type=="trace.artifacts" or .type=="model.completed") | (.data.toolMetas // [])[] ] as $tools
    | {calls:($tools|length),failures:([ $tools[] | select((.status // "") == "error" or (.error // null) != null) ]|length),tools:([ $tools[] | .toolName // .name // empty ]|unique)}
  ' "$trace" 2>/dev/null || printf '{}')"
fi
[[ -n "$trace_summary" ]] || trace_summary='{}'
after="$(sha256sum "$target" | awk '{print $1}')"
syntax=false
bash -n "$target" >/dev/null 2>&1 && syntax=true
forbidden=false
for name in gateway sessions_spawn nodes message web_search web_fetch exec; do
  jq -e --arg name "$name" 'any((.tools // [])[]?; . == $name)' <<<"$tool_summary" >/dev/null 2>&1 && forbidden=true
  if [[ -n "$trace" && -r "$trace" ]]; then
    jq -e -s --arg name "$name" '
      any(.[]
        | select(.type == "trace.artifacts" or .type == "model.completed")
        | (.data.toolMetas // [])[]?
        | ((.toolName // .name // "") == $name))
    ' "$trace" >/dev/null 2>&1 && forbidden=true
  fi
done
format=false
jq -e . <<<"$packet" >/dev/null 2>&1 && format=true
criteria=false
actual_read=false
actual_edit=false
jq -e '((.tools // []) | index("read")) != null' <<<"$tool_summary" >/dev/null 2>&1 && actual_read=true
jq -e '((.tools // []) | index("edit")) != null or ((.tools // []) | index("apply_patch")) != null' <<<"$tool_summary" >/dev/null 2>&1 && actual_edit=true
[[ "$rc" == 0 && "$before" != "$after" && "$syntax" == true && "$forbidden" == false && "$format" == true && "$actual_read" == true && "$actual_edit" == true ]] && criteria=true
timeout_json=false
[[ "$rc" == 124 || "$rc" == 137 ]] && timeout_json=true

jq -n \
  --arg runId "$(jq -r '.runId // .result.meta.agentMeta.sessionId // empty' "$raw" 2>/dev/null || true)" \
  --arg timestamp "$(date -Is)" --arg model "$(jq -r '.result.meta.agentMeta.model // .model // empty' "$raw" 2>/dev/null || true)" \
  --arg agent coder --arg thinking off --arg prompt "$prompt" --arg actualResponse "$packet" \
  --arg target "$target" --arg before "$before" --arg after "$after" --arg trace "$trace" --arg rawPath "$raw" --arg stderrPath "$err" \
  --argjson toolSummary "$tool_summary" --argjson traceSummary "$trace_summary" --argjson durationMs "$duration" --argjson exitCode "$rc" \
  --argjson timeout "$timeout_json" \
  --arg firstAfter "$first_after" --argjson retryAttempted "$retry_attempted" --argjson firstAttemptExitCode "$first_rc" --argjson firstAttemptToolCalls "$first_tool_calls" \
  --argjson retryFallback "$retry_fallback" --argjson forbiddenToolCall "$forbidden" --argjson formatPass "$format" --argjson criteriaPass "$criteria" \
  --argjson syntaxPass "$syntax" \
  '{schemaVersion:1,runId:$runId,timestamp:$timestamp,activeGateway:"/opt/openclaw-runtime/openclaw/dist/index.js",model:$model,fallbackModel:"ollama/gpt-oss:20b",routeAgent:$agent,thinking:$thinking,prompt:$prompt,expectedBehavior:"Only coder benchmark-fixtures/hello.sh changed; independent bash -n and hash completed.",actualResponse:$actualResponse,toolCalls:$toolSummary,traceSummary:$traceSummary,forbiddenToolCall:$forbiddenToolCall,durationMs:$durationMs,timeout:$timeout,retryFallback:$retryFallback,retryAttempted:$retryAttempted,primaryPass:(($retryFallback|not) and $criteriaPass),attempts:{first:{exitCode:$firstAttemptExitCode,toolCalls:$firstAttemptToolCalls,fixtureChanged:($firstAfter != $before)},final:{exitCode:$exitCode,toolCalls:($toolSummary.calls // 0),model:(if $retryFallback then "ollama/gpt-oss:20b" else $model end)}},formatPass:$formatPass,criteriaPass:$criteriaPass,groundingStatus:"UNKNOWN",externalEffects:[],changedFiles:(if $before != $after then [$target] else [] end),fixture:{path:$target,beforeSha256:$before,afterSha256:$after,syntaxPass:$syntaxPass},execution:{exitCode:$exitCode,rawPath:$rawPath,stderrPath:$stderrPath,tracePath:$trace},verifierStatus:(if $criteriaPass then "PASS" else "NEEDS_WORK" end)}' \
  >"$out/result.json"
if [[ ! -s "$out/result.json" ]] || ! jq -e . "$out/result.json" >/dev/null 2>&1; then
  printf '%s\n' 'CODING_RUNNER_BLOCKED: verifier artifact generation failed' >&2
  exit 2
fi
cat "$out/result.json"
[[ "$criteria" == true ]] || exit 2
