#!/usr/bin/env bash
set -u -o pipefail

if [[ $# -lt 1 || $# -gt 2 ]]; then
  printf 'usage: %s <message> [--route-only]\n' "$0" >&2
  exit 2
fi

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
message="$1"
mode="${2:-}"
[[ -n "$message" ]] || { printf '%s\n' 'ROUTED_AGENT_BLOCKED: message missing' >&2; exit 2; }

request="$(mktemp /tmp/openclaw-routed-agent.XXXXXX.json)"
route="$(mktemp /tmp/openclaw-routed-agent-route.XXXXXX.json)"
result="$(mktemp /tmp/openclaw-routed-agent-result.XXXXXX.json)"
trap 'gio trash "$request" "$route" "$result" >/dev/null 2>&1 || true' EXIT

jq -n --arg message "$message" '{message:$message}' > "$request" || exit 2
bash "$root/verification/select-agent-route.sh" "$request" > "$route" || exit 2

if [[ "$mode" == "--route-only" ]]; then
  jq . "$route"
  exit 0
fi
[[ -z "$mode" ]] || { printf '%s\n' 'ROUTED_AGENT_BLOCKED: unknown option' >&2; exit 2; }

source "$root/verification/openclaw-cli.sh"
openclaw_cli_available || { printf '%s\n' 'ROUTED_AGENT_BLOCKED: openclaw unavailable' >&2; exit 2; }
agent="$(jq -r .agent "$route")"
model="$(jq -r .model "$route")"
reasoning="$(jq -r .reasoning "$route")"
openclaw_cli agent --agent "$agent" --model "$model" --thinking "$reasoning" --message "$message" --json > "$result" || exit 2
answer="$(jq -r '.result.payloads[0].text // ""' "$result")"

# Low route-match confidence only decides whether it's worth a cheap evaluator
# double-check here. The heavy escalation model itself is never called live
# (see escalation.usageNote: batch/off-hours only) — a disagreeing evaluator
# just queues the turn for verification/run-escalation-batch.sh to pick up later.
queued=false
if [[ "$(jq -r '.escalation // "null"' "$route")" != "null" ]]; then
  eval_config="$root/config/agent-routing.json"
  eval_agent="$(jq -r '.routes[] | select(.id=="verify") | .agent' "$eval_config")"
  eval_model="$(jq -r '.routes[] | select(.id=="verify") | .model' "$eval_config")"
  verdict_file="$(mktemp /tmp/openclaw-routed-agent-verdict.XXXXXX.json)"
  verdict_prompt="User asked: ${message}
Assistant answered: ${answer}
Judge only whether this answer is confident and correct. Reply with exactly one word: PASS or FAIL."
  if openclaw_cli agent --agent "$eval_agent" --model "$eval_model" --thinking low --message "$verdict_prompt" --json > "$verdict_file" 2>/dev/null; then
    verdict="$(jq -r '.result.payloads[0].text // ""' "$verdict_file" | tr -d '[:space:]' | tr '[:lower:]' '[:upper:]')"
  else
    verdict="FAIL"
  fi
  rm -f "$verdict_file"
  if [[ "$verdict" != "PASS"* ]]; then
    queue_dir="$root/verification/escalation/runs"
    mkdir -p "$queue_dir"
    jq -n --arg message "$message" --arg answer "$answer" --arg verdict "$verdict" \
      --slurpfile route "$route" --arg queuedAt "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
      '{queuedAt:$queuedAt,message:$message,mainAnswer:$answer,evaluatorVerdict:$verdict,route:$route[0]}' \
      >> "$queue_dir/queue.jsonl"
    queued=true
  fi
fi
jq -n --slurpfile route "$route" --slurpfile result "$result" --argjson queued "$queued" '{schemaVersion:1,route:$route[0],escalationQueued:$queued,result:$result[0]}'
