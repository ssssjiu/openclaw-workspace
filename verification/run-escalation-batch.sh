#!/usr/bin/env bash
set -u -o pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# Must match plugins/agent-model-router/index.js's ESCALATION_STATE_DIR: the
# producer (Gateway agent_end hook) writes here, so the consumer has to read
# the same place. Production's Gateway workspace is read-only, so this
# defaults under OPENCLAW_STATE_DIR there; falls back to the workspace tree
# for candidate/dev setups where OPENCLAW_STATE_DIR isn't set.
queue_dir="${OPENCLAW_ESCALATION_STATE_DIR:-${OPENCLAW_STATE_DIR:+$OPENCLAW_STATE_DIR/escalation}}"
queue_dir="${queue_dir:-$root/verification/escalation/runs}"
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
  # A non-zero exit is not the only failure signal: the CLI can exit 0 with
  # a graceful {"status":"timeout","result":{"aborted":true,...}} envelope
  # (deepseek-r1:32b hit this after ~10 minutes) — check the envelope
  # content too, not just the exit code, before accepting an attempt.
  attempt_ok() {
    jq -e '(.status // "ok") != "timeout" and ((.result.aborted // false) == false)' "$1" >/dev/null 2>&1
  }
  used_model="$model"
  if ! openclaw_cli agent --agent evaluator --model "$model" --thinking high --message "$prompt" --json > "$result_file" 2>/dev/null || ! attempt_ok "$result_file"; then
    used_model="$fallback_model"
    if ! openclaw_cli agent --agent evaluator --model "$fallback_model" --thinking high --message "$prompt" --json > "$result_file" 2>/dev/null || ! attempt_ok "$result_file"; then
      printf '%s\n' "$entry" >> "$remaining_file"
      continue
    fi
  fi
  jq --slurpfile original <(printf '%s' "$entry") --arg usedModel "$used_model" \
    '. + {originalEntry:$original[0], usedModel:$usedModel}' "$result_file" > "${result_file}.tmp" \
    && mv "${result_file}.tmp" "$result_file"
  processed=$((processed + 1))
done

mv "$remaining_file" "$queue_file"
trap - EXIT
printf 'ESCALATION_BATCH_PASS: processed=%d remaining=%d\n' "$processed" "$(wc -l < "$queue_file")"
