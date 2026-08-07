#!/usr/bin/env bash
set -u -o pipefail

if [[ $# -ne 1 ]]; then
  printf 'usage: %s <request.json>\n' "$0" >&2
  exit 2
fi

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
config="${OPENCLAW_AGENT_ROUTING_CONFIG:-$root/config/agent-routing.json}"
request="$1"

jq -e 'type=="object" and (.message|type=="string" and length>0)' "$request" >/dev/null || {
  printf '%s\n' 'ROUTING_BLOCKED: request schema invalid' >&2
  exit 2
}
jq -e 'type=="object" and (.default.agent|type=="string") and (.routes|type=="array") and all(.routes[]; (.id|type=="string") and (.whenAny|type=="array") and (.agent|type=="string") and (.model|type=="string") and (.reasoning|IN("off","low","medium","high")) and (.approvalRequired|type=="boolean") and ((.prefixes // [])|type=="array"))' "$config" >/dev/null || {
  printf '%s\n' 'ROUTING_BLOCKED: routing config invalid' >&2
  exit 2
}

message="$(jq -r .message "$request")"
jq -n --arg message "$message" --slurpfile config "$config" '
  ($config[0]) as $c |
  ([$c.routes[]? as $route | $route.prefixes[]? as $prefix | select($message|startswith($prefix)) | $route] | first) as $explicit |
  ([$c.routes[]? as $route | $route.whenAny[]? as $needle | select($message|ascii_downcase|contains($needle|ascii_downcase)) | $route] | first) as $keyword |
  ($explicit // $keyword // $c.default) as $selected |
  (if $explicit then "explicit-prefix" elif $keyword then "keyword-fallback" else "default" end) as $method |
  (if $explicit then "high" elif $keyword then "medium" else "low" end) as $confidence |
  (if $selected.approvalRequired then true else false end) as $approval |
  {schemaVersion:1,routeId:($selected.id // "default"),agent:$selected.agent,model:$selected.model,reasoning:$selected.reasoning,approvalRequired:$approval,confidence:$confidence,method:$method,reasons:(if $explicit then ["user-explicit-prefix"] elif $keyword then ["configured-keyword-match"] else ["no-route-match"] end),matchedMessage:$message}
'
