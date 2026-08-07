#!/usr/bin/env bash
set -u -o pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$root/verification/openclaw-cli.sh"
openclaw_cli_available || { printf '%s\n' 'LIVE_AGENT_BUDGET_BLOCKED: openclaw unavailable' >&2; exit 2; }

output="$(mktemp /tmp/openclaw-live-budget.XXXXXX.json)"
trap 'gio trash "$output" >/dev/null 2>&1 || true' EXIT
session_key="agent:main:live-budget-check-$(date +%s%N)"

openclaw_cli agent --agent main --session-key "$session_key" --thinking low \
  --timeout 120 --json \
  --message 'Answer in exactly one sentence: what is a tool? Do not call tools or claim external effects.' \
  > "$output" || { printf '%s\n' 'LIVE_AGENT_BUDGET_BLOCKED: agent invocation failed' >&2; exit 2; }

jq -e '
  ((.result.meta.agentMeta // .meta.agentMeta) | type == "object") and
  ((.result.meta.agentMeta // .meta.agentMeta).contextTokens >= 32768) and
  ((.result.meta.agentMeta // .meta.agentMeta).model == "gpt-oss:20b" or
   (.result.meta.agentMeta // .meta.agentMeta).model == "ollama/gpt-oss:20b") and
  ((.result.meta.agentMeta // .meta.agentMeta).contextBudgetStatus.overflowTokens == 0)
' "$output" >/dev/null || {
  jq '{model:(.result.meta.agentMeta // .meta.agentMeta).model,contextTokens:(.result.meta.agentMeta // .meta.agentMeta).contextTokens,contextBudgetStatus:(.result.meta.agentMeta // .meta.agentMeta).contextBudgetStatus}' "$output" >&2
  printf '%s\n' 'LIVE_AGENT_BUDGET_BLOCKED: active Gateway budget is not the promoted configuration' >&2
  exit 2
}

jq '{status:"LIVE_AGENT_BUDGET_PASS",model:(.result.meta.agentMeta // .meta.agentMeta).model,contextTokens:(.result.meta.agentMeta // .meta.agentMeta).contextTokens,contextBudgetStatus:(.result.meta.agentMeta // .meta.agentMeta).contextBudgetStatus}' "$output"
