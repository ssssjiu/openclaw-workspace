#!/usr/bin/env bash
set -u -o pipefail

usage() {
  printf '%s\n' 'usage: graph-registry.sh <acquire|close|inspect> <graph-id> [run-id] [owner-key] [session-prefix] [ttl-seconds|status]' >&2
  exit 2
}
[[ $# -ge 2 ]] || usage

workspace="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
registry="$workspace/loops/graph-registry.json"
lock="$workspace/loops/.graph-registry.lock"
graph_id="$2"
[[ "$graph_id" =~ ^[A-Za-z0-9._:/-]{1,180}$ ]] || { printf '%s\n' 'BLOCKED_GRAPH_REGISTRY: unsafe graph id' >&2; exit 2; }
mkdir -p "$(dirname "$registry")"
exec 9>"$lock"
flock -x 9

if [[ ! -e "$registry" ]]; then
  printf '%s\n' '{"schemaVersion":1,"graphs":{}}' > "$registry"
fi
[[ ! -L "$registry" && -f "$registry" ]] || { printf '%s\n' 'BLOCKED_GRAPH_REGISTRY: registry must be a regular file' >&2; exit 2; }
jq -e '.schemaVersion == 1 and (.graphs|type) == "object"' "$registry" >/dev/null 2>&1 || { printf '%s\n' 'BLOCKED_GRAPH_REGISTRY: invalid registry' >&2; exit 2; }

case "$1" in
  acquire)
    [[ $# -eq 6 ]] || usage
    run_id="$3"; owner_key="$4"; session_prefix="$5"; ttl="$6"
    [[ "$run_id" =~ ^[A-Za-z0-9._:/-]{1,180}$ && -n "$owner_key" && "$owner_key" != *[[:space:]]* && -n "$session_prefix" && "$session_prefix" != *[[:space:]]* ]] || { printf '%s\n' 'BLOCKED_GRAPH_REGISTRY: invalid binding' >&2; exit 2; }
    [[ "$ttl" =~ ^[1-9][0-9]{0,3}$ && "$ttl" -le 3600 ]] || { printf '%s\n' 'BLOCKED_GRAPH_REGISTRY: ttl must be 1..3600 seconds' >&2; exit 2; }
    now="$(date +%s)"; expires=$((now + ttl))
    jq -e --arg graph "$graph_id" '(.graphs[$graph].status // "") != "ACTIVE"' "$registry" >/dev/null || { printf '%s\n' 'BLOCKED_GRAPH_REGISTRY: graph already active' >&2; exit 2; }
    tmp="${registry}.tmp.$$"
    jq --arg graph "$graph_id" --arg run "$run_id" --arg owner "$owner_key" --arg prefix "$session_prefix" --argjson issued "$now" --argjson expires "$expires" '.graphs[$graph]={status:"ACTIVE",graphId:$graph,runId:$run,ownerKey:$owner,sessionPrefixes:($prefix|split(",")),issuedAt:$issued,expiresAt:$expires}' "$registry" > "$tmp" && mv -f -- "$tmp" "$registry"
    printf 'GRAPH_REGISTRY_ACQUIRED graphId=%s expiresAt=%s\n' "$graph_id" "$expires"
    ;;
  close)
    [[ $# -eq 3 ]] || usage
    status="${3}"
    [[ "$status" =~ ^(COMPLETED|BLOCKED|REVOKED)$ ]] || { printf '%s\n' 'BLOCKED_GRAPH_REGISTRY: invalid close status' >&2; exit 2; }
    jq -e --arg graph "$graph_id" '.graphs[$graph].status == "ACTIVE"' "$registry" >/dev/null || { printf '%s\n' 'BLOCKED_GRAPH_REGISTRY: active graph missing' >&2; exit 2; }
    tmp="${registry}.tmp.$$"
    jq --arg graph "$graph_id" --arg status "$status" --argjson closed "$(date +%s)" '.graphs[$graph].status=$status | .graphs[$graph].closedAt=$closed' "$registry" > "$tmp" && mv -f -- "$tmp" "$registry"
    printf 'GRAPH_REGISTRY_CLOSED graphId=%s status=%s\n' "$graph_id" "$status"
    ;;
  inspect)
    [[ $# -eq 3 ]] || usage
    session_key="$3"; now="$(date +%s)"
    jq -e --arg graph "$graph_id" --arg session "$session_key" --argjson now "$now" '.graphs[$graph].status == "ACTIVE" and .graphs[$graph].expiresAt > $now and any(.graphs[$graph].sessionPrefixes[]?; $session | startswith(.))' "$registry" >/dev/null || { printf '%s\n' 'BLOCKED_GRAPH_REGISTRY: graph/session binding invalid or expired' >&2; exit 2; }
    printf 'GRAPH_REGISTRY_PASS graphId=%s\n' "$graph_id"
    ;;
  *) usage ;;
esac
