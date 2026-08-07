#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -lt 1 || $# -gt 4 ]]; then printf 'usage: %s <state.json> [tool-actions] [now-epoch] [tokens]\n' "$0" >&2; exit 2; fi
state="$1"
tool_actions="${2:-}"
now="${3:-$(date +%s)}"
tokens="${4:-}"
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fail() { printf 'LOOP_BUDGET_BLOCKED: %s\n' "$1" >&2; exit 2; }
if [[ -z "$tool_actions" && -f "$state" ]]; then tool_actions="$(jq -r '.toolActions // empty' "$state")"; fi
if [[ -z "$tokens" && -f "$state" ]]; then tokens="$(jq -r '.tokenUsage // empty' "$state")"; fi
bash "$root/verification/validate-loop-state.sh" "$state" >/dev/null || exit $?
[[ "$tool_actions" =~ ^[0-9]+$ && "$tokens" =~ ^[0-9]+$ && "$now" =~ ^[0-9]+$ ]] || fail 'numeric budget inputs required'
status="$(jq -r '.status' "$state")"
case "$status" in
  SUCCEEDED|NEEDS_WORK|BLOCKED|BLOCKED_EVALUATION) printf 'LOOP_BUDGET_TERMINAL status=%s\n' "$status"; exit 0 ;;
esac
started_at="$(jq -r '.startedAt' "$state")"
started="$(date -d "$started_at" +%s 2>/dev/null || true)"
[[ "$started" =~ ^[0-9]+$ ]] || fail 'startedAt is not parseable'
elapsed=$((now - started))
(( elapsed >= 0 )) || fail 'clock moved backwards'
max_seconds="$(jq -r '.budgets.maxTotalSeconds' "$state")"
max_actions="$(jq -r '.budgets.maxToolActions' "$state")"
max_tokens="$(jq -r '.budgets.maxTokens' "$state")"
retry_count="$(jq -r '.retryCount' "$state")"
max_retries="$(jq -r '.budgets.maxRetries' "$state")"
same_error_count="$(jq -r '.sameErrorCount' "$state")"
max_same_error="$(jq -r '.budgets.maxSameError' "$state")"
(( elapsed <= max_seconds )) || fail "time budget exceeded elapsed=${elapsed}s max=${max_seconds}s"
(( tool_actions <= max_actions )) || fail "tool-action budget exceeded actions=${tool_actions} max=${max_actions}"
(( tokens <= max_tokens )) || fail "token budget exceeded tokens=${tokens} max=${max_tokens}"
(( retry_count <= max_retries )) || fail "retry budget exceeded retries=${retry_count}"
(( same_error_count <= max_same_error )) || fail "repeated-error budget exceeded count=${same_error_count} max=${max_same_error}"
printf 'LOOP_BUDGET_PASS elapsed=%ss toolActions=%s tokens=%s retries=%s sameError=%s\n' "$elapsed" "$tool_actions" "$tokens" "$retry_count" "$same_error_count"
