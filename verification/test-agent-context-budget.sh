#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
config="${OPENCLAW_CONFIG_PATH:-$HOME/.openclaw/openclaw.json}"
workspace="${OPENCLAW_WORKSPACE:-$root}"
[[ -f "$config" ]] || { printf '%s\n' 'CONTEXT_BUDGET_BLOCKED: config missing' >&2; exit 2; }
bootstrap_bytes="$(wc -c < "$workspace/AGENTS.md" 2>/dev/null || printf 0)"
context_window="$(jq -r '.models.providers.ollama.models[] | select(.id=="qwen3.5:9b") | .contextWindow // 0' "$config" 2>/dev/null || printf 0)"
max_tokens="$(jq -r '.models.providers.ollama.models[] | select(.id=="qwen3.5:9b") | .maxTokens // 0' "$config" 2>/dev/null || printf 0)"
effective_context="$(jq -r '.agents.defaults.contextTokens // 0' "$config" 2>/dev/null || printf 0)"
[[ "$bootstrap_bytes" =~ ^[0-9]+$ && "$context_window" =~ ^[0-9]+$ && "$max_tokens" =~ ^[0-9]+$ && "$effective_context" =~ ^[0-9]+$ ]] || { printf '%s\n' 'CONTEXT_BUDGET_BLOCKED: values unavailable' >&2; exit 2; }
(( bootstrap_bytes <= 6000 )) || { printf 'CONTEXT_BUDGET_BLOCKED: AGENTS.md bytes=%s\n' "$bootstrap_bytes" >&2; exit 2; }
(( context_window >= 32768 )) || { printf 'CONTEXT_BUDGET_BLOCKED: qwen contextWindow=%s\n' "$context_window" >&2; exit 2; }
(( max_tokens >= 4096 )) || { printf 'CONTEXT_BUDGET_BLOCKED: qwen maxTokens=%s\n' "$max_tokens" >&2; exit 2; }
(( effective_context >= 32768 )) || { printf 'CONTEXT_BUDGET_BLOCKED: effective contextTokens=%s\n' "$effective_context" >&2; exit 2; }
printf 'CONTEXT_BUDGET_PASS bootstrapBytes=%s qwenContextWindow=%s qwenMaxTokens=%s effectiveContextTokens=%s\n' "$bootstrap_bytes" "$context_window" "$max_tokens" "$effective_context"
