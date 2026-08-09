#!/usr/bin/env bash
set -u -o pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
queue_dir="$root/verification/escalation/runs"
queue_file="$queue_dir/queue.jsonl"
results_dir="$queue_dir/results"
mkdir -p "$results_dir"

[[ -f "$queue_file" ]] || { printf '%s\n' 'ESCALATION_BATCH_EMPTY: no queue file'; exit 0; }
mapfile -t entries < "$queue_file"
[[ ${#entries[@]} -gt 0 ]] || { printf '%s\n' 'ESCALATION_BATCH_EMPTY: queue has no entries'; exit 0; }

config="$root/config/agent-routing.json"
model="$(jq -r .escalation.model "$config")"
fallback_model="$(jq -r .escalation.fallbackModel "$config")"

source "$root/verification/openclaw-cli.sh"
openclaw_cli_available || { printf '%s\n' 'ESCALATION_BATCH_BLOCKED: openclaw unavailable' >&2; exit 2; }

processed=0
remaining_file="$(mktemp /tmp/openclaw-escalation-remaining.XXXXXX)"
trap 'rm -f "$remaining_file"' EXIT

for entry in "${entries[@]}"; do
  [[ -n "$entry" ]] || continue
  message="$(jq -r .message <<<"$entry")"
  ts="$(date -u +%Y%m%dT%H%M%SZ)"
  result_file="$results_dir/${ts}-$$-${processed}.json"
  prompt="Re-review this exchange with more capacity than the first pass.
User asked: ${message}
Original assistant answer: $(jq -r .mainAnswer <<<"$entry")
Evaluator's original verdict: $(jq -r .evaluatorVerdict <<<"$entry")
Give the best final answer to the user's original question."
  used_model="$model"
  if ! openclaw_cli agent --agent evaluator --model "$model" --thinking high --message "$prompt" --json > "$result_file" 2>/dev/null; then
    used_model="$fallback_model"
    openclaw_cli agent --agent evaluator --model "$fallback_model" --thinking high --message "$prompt" --json > "$result_file" 2>/dev/null || {
      printf '%s\n' "$entry" >> "$remaining_file"
      continue
    }
  fi
  jq --slurpfile original <(printf '%s' "$entry") --arg usedModel "$used_model" \
    '. + {originalEntry:$original[0], usedModel:$usedModel}' "$result_file" > "${result_file}.tmp" \
    && mv "${result_file}.tmp" "$result_file"
  processed=$((processed + 1))
done

mv "$remaining_file" "$queue_file"
trap - EXIT
printf 'ESCALATION_BATCH_PASS: processed=%d remaining=%d\n' "$processed" "$(wc -l < "$queue_file")"
