#!/usr/bin/env bash
set -u -o pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source_config="${1:-$HOME/.openclaw/openclaw.json}"
tmp="$(mktemp /tmp/openclaw-skill-discovery.XXXXXX.json)"
trap 'rm -f -- "$tmp"' EXIT

[[ -f "$source_config" ]] || {
  printf '%s\n' 'SKILL_DISCOVERY_TEST_BLOCKED: source config missing' >&2
  exit 2
}

bash "$root/deployment/render-gateway-config.sh" \
  "$source_config" "$tmp" \
  /opt/openclaw-workspace /opt/openclaw-workspace /etc/openclaw >/dev/null || exit 2

jq -e '
  (.skills.load.extraDirs | index("/opt/openclaw-workspace/skills") != null)
  and (.tools.toolSearch == false)
  and ([.agents.list[] | select(.id == "research") | .skills[]?]
       | index("source-grounded-research") != null)
  and ([.agents.list[] | select(.id == "research") | .tools.alsoAllow[]?]
       | (index("web_search") != null and index("web_fetch") != null))
  and ([.agents.list[] | select(.id == "research") | .contextTokens] | first) >= 32768
' "$tmp" >/dev/null || {
  printf '%s\n' 'SKILL_DISCOVERY_TEST_BLOCKED: shared skill root or research skill missing' >&2
  exit 2
}

printf '%s\n' 'SKILL_DISCOVERY_TEST_PASS'
