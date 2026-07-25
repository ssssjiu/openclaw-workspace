#!/usr/bin/env bash
set -u -o pipefail

if [[ $# -ne 1 ]]; then
  printf 'usage: %s <gateway-health.json>\n' "$0" >&2
  exit 2
fi
file="$1"
fail() { printf 'GATEWAY_HEALTH_EVIDENCE_BLOCKED: %s\n' "$1" >&2; exit 2; }
[[ -f "$file" ]] || fail 'evidence file missing'
jq -e '
  type == "object" and
  .ok == true and
  (.ts|type=="number") and
  (.eventLoop.degraded == false) and
  (.plugins.errors|type=="array" and length == 0) and
  (.channels.discord.connected == true) and
  (.channels.discord.lastError == null)
' "$file" >/dev/null || fail 'Gateway health evidence is not a clean PASS'
printf '%s\n' 'GATEWAY_HEALTH_EVIDENCE_PASS'
