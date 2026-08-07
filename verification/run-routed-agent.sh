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
jq -n --slurpfile route "$route" --slurpfile result "$result" '{schemaVersion:1,route:$route[0],result:$result[0]}'
