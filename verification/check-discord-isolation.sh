#!/usr/bin/env bash
set -u -o pipefail

config="${OPENCLAW_CONFIG_PATH:-$HOME/.openclaw/openclaw.json}"
fail() { printf 'DISCORD_ISOLATION_BLOCKED: %s\n' "$1" >&2; exit 2; }
[[ -f "$config" ]] || fail 'config missing'

main_guilds="$(jq -r '[.bindings[]? | select(.match.channel=="discord" and .agentId=="main") | .match.guildId] | unique | join(",")' "$config" 2>/dev/null)" || fail 'invalid config JSON'
social_guilds="$(jq -r '[.bindings[]? | select(.match.channel=="discord" and .agentId=="social") | .match.guildId] | unique | join(",")' "$config")" || fail 'invalid Discord bindings'
[[ -n "$main_guilds" && -n "$social_guilds" && "$main_guilds" != "$social_guilds" ]] || fail 'personal/public guild bindings missing or overlap'

jq -e '
  .channels.discord.dmPolicy == "allowlist" and
  .channels.discord.groupPolicy == "allowlist" and
  ([.bindings[]? | select(.match.channel=="discord" and (.agentId=="main" or .agentId=="social")) | .match.guildId] | length) == 2 and
  (([.agents.list[]? | select(.id=="main") | .workspace] | unique | length) == 1) and
  (([.agents.list[]? | select(.id=="social") | .workspace] | unique | length) == 1) and
  (([.agents.list[]? | select(.id=="main") | .workspace] | first) != ([.agents.list[]? | select(.id=="social") | .workspace] | first)) and
  ([.agents.list[]? | select(.id=="social") | .tools.deny[]?] | index("gateway")) != null and
  ([.agents.list[]? | select(.id=="social") | .tools.deny[]?] | index("sessions_spawn")) != null and
  ([.agents.list[]? | select(.id=="social") | .tools.alsoAllow[]?] | any(. == "exec" or . == "process" or . == "write" or . == "edit" or . == "apply_patch" or . == "gateway" or . == "nodes")) == false and
  ([.agents.list[]? | select(.id=="social") | (.tools.elevated.enabled // false)] | all(. == false))
' "$config" >/dev/null || fail 'Discord routing or public-agent isolation contract failed'

printf 'DISCORD_ISOLATION_INTACT\n'
printf 'personalGuilds=%s\npublicGuilds=%s\n' "$main_guilds" "$social_guilds"
