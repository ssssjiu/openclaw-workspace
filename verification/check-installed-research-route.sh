#!/usr/bin/env bash
set -u -o pipefail

if [[ $# -ne 1 ]]; then
  printf 'usage: %s <rendered-config.json>\n' "$0" >&2
  exit 2
fi

config="$1"
[[ -f "$config" ]] || { printf '%s\n' 'RESEARCH_ROUTE_BLOCKED: config missing' >&2; exit 2; }
jq -e '
  (.tools.toolSearch == false)
  and ([.agents.list[]? | select(.id == "research")][0] | .model.primary == "ollama/gpt-oss:20b")
  and ([.agents.list[]? | select(.id == "research")][0] | .contextTokens >= 32768)
  and ([.agents.list[]? | select(.id == "research")][0] | (.tools.alsoAllow // []) | index("web_search") != null)
  and ([.agents.list[]? | select(.id == "research")][0] | (.tools.alsoAllow // []) | index("web_fetch") != null)
' "$config" >/dev/null 2>&1 || {
  printf '%s\n' 'RESEARCH_ROUTE_BLOCKED: rendered research route contract invalid' >&2
  exit 2
}
printf '%s\n' 'RESEARCH_ROUTE_PASS'
