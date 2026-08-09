#!/usr/bin/env bash
set -euo pipefail

usage() {
  printf '%s\n' 'usage: sudo bash deployment/install-public-package.sh <runtime-source> <source-config> <approver-id> <gateway-secrets.json>' >&2
  exit 2
}

[[ $# -eq 4 ]] || usage
[[ "$(id -u)" == 0 ]] || { printf '%s\n' 'PUBLIC_INSTALL_BLOCKED: root is required' >&2; exit 2; }

package_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
runtime_source="$(realpath "$1")"
source_config="$(realpath "$2")"
approver_id="$3"
gateway_secrets_source="$(realpath "$4")"

workspace_install_root="${OPENCLAW_WORKSPACE_INSTALL_ROOT:-/opt/openclaw-workspace}"
runtime_install_root="${OPENCLAW_RUNTIME_INSTALL_ROOT:-/opt/openclaw-runtime}"
config_root="${OPENCLAW_CONFIG_ROOT:-/etc/openclaw}"
gateway_state_root="${OPENCLAW_GATEWAY_STATE_ROOT:-/var/lib/openclaw-gateway}"
broker_state_root="${OPENCLAW_BROKER_STATE_ROOT:-/var/lib/openclaw-broker}"
broker_socket="${OPENCLAW_BROKER_SOCKET:-/run/openclaw-broker/broker.sock}"
broker_run_root="${OPENCLAW_BROKER_RUN_ROOT:-${broker_socket%/*}}"
for path_value in "$workspace_install_root" "$runtime_install_root" "$config_root" "$gateway_state_root" "$broker_state_root" "$broker_socket" "$broker_run_root"; do
  [[ "$path_value" == /* && "$path_value" != / && "$path_value" != *$'\n'* ]] || {
    printf '%s\n' 'PUBLIC_INSTALL_BLOCKED: install paths must be absolute, non-root paths' >&2
    exit 2
  }
done
export OPENCLAW_WORKSPACE_INSTALL_ROOT="$workspace_install_root"
export OPENCLAW_RUNTIME_INSTALL_ROOT="$runtime_install_root"
export OPENCLAW_CONFIG_ROOT="$config_root"
export OPENCLAW_GATEWAY_STATE_ROOT="$gateway_state_root"
export OPENCLAW_BROKER_STATE_ROOT="$broker_state_root"
export OPENCLAW_BROKER_SOCKET="$broker_socket"
export OPENCLAW_BROKER_RUN_ROOT="$broker_run_root"

[[ -f "$package_root/PUBLIC_PACKAGE_MANIFEST.json" ]] || {
  printf '%s\n' 'PUBLIC_INSTALL_BLOCKED: run from a generated public package' >&2
  exit 2
}
[[ -d "$runtime_source" && -f "$source_config" && -n "$approver_id" && -f "$gateway_secrets_source" ]] || {
  printf '%s\n' 'PUBLIC_INSTALL_BLOCKED: runtime, source config, approver ID, and Gateway secret file are required' >&2
  exit 2
}
[[ "$approver_id" =~ ^discord:[0-9]+$ ]] || {
  printf '%s\n' 'PUBLIC_INSTALL_BLOCKED: approver ID must use discord:<numeric-user-id>' >&2
  exit 2
}
jq empty "$gateway_secrets_source" >/dev/null || {
  printf '%s\n' 'PUBLIC_INSTALL_BLOCKED: Gateway secret file is not valid JSON' >&2
  exit 2
}

discord_token="${DISCORD_BOT_TOKEN:-}"
if [[ -z "$discord_token" && -t 0 ]]; then
  printf '%s' 'Discord bot token (input hidden): ' >&2
  IFS= read -r -s discord_token
  printf '\n' >&2
fi
[[ -n "$discord_token" ]] || {
  printf '%s\n' 'PUBLIC_INSTALL_BLOCKED: Discord bot token is required (set DISCORD_BOT_TOKEN or use an interactive terminal)' >&2
  exit 2
}

privileged_mode=--apply
[[ "${OPENCLAW_PUBLIC_INSTALL_MODE:-apply}" == refresh ]] && privileged_mode=--refresh
bash "$package_root/deployment/install-privileged-runtime.sh" "$privileged_mode" "$package_root" "$runtime_source"
# Mode 1770 (not 750): the Gateway process writes its own
# last-known-good config backup (config.json.last-good) directly into this
# directory at startup. Group-write is required for that self-write; the
# sticky bit keeps it safe by only letting openclaw-gateway delete/rename
# files it created itself, never the root-owned openclaw.json/secrets files.
install -d -o root -g openclaw-gateway -m 1770 "$config_root"
cfg_tmp="$(mktemp /tmp/openclaw-public-config.XXXXXX.json)"
runtime_tmp="$(mktemp /tmp/openclaw-public-runtime.XXXXXX.json)"
discord_tmp="$(mktemp /tmp/openclaw-public-discord.XXXXXX.env)"
trap 'rm -f -- "$cfg_tmp" "$runtime_tmp" "$discord_tmp"' EXIT

bash "$package_root/deployment/render-gateway-config.sh" \
  "$source_config" "$cfg_tmp" \
  "$workspace_install_root" "$runtime_install_root/openclaw/dist" "$config_root"
approver_numeric="${approver_id#discord:}"
jq --arg approver "$approver_numeric" '
  (.channels.discord.execApprovals //= {})
  | .channels.discord.execApprovals.approvers=[$approver]
' "$cfg_tmp" > "$cfg_tmp.with-approver"
mv -- "$cfg_tmp.with-approver" "$cfg_tmp"
install -o root -g openclaw-gateway -m 640 "$cfg_tmp" "$config_root/openclaw.json"

jq --arg approver "$approver_id" \
   --arg workspace "$workspace_install_root" \
   --arg capabilityRoot "$broker_state_root/capabilities" \
   --arg brokerSocket "$broker_socket" \
   '.approver=$approver | .workspaceRoot=$workspace | .capabilityRoot=$capabilityRoot | .brokerSocket=$brokerSocket' \
  "$package_root/config/runtime.example.json" > "$runtime_tmp"
install -o root -g openclaw-gateway -m 640 "$runtime_tmp" "$config_root/runtime.json"

printf '%s=%s\n' DISCORD_BOT_TOKEN "$discord_token" > "$discord_tmp"
install -o openclaw-gateway -g openclaw-gateway -m 600 "$discord_tmp" "$config_root/discord.env"
if [[ "$gateway_secrets_source" == "$config_root/gateway-secrets.json" ]]; then
  chown openclaw-gateway:openclaw-gateway "$config_root/gateway-secrets.json"
  chmod 600 "$config_root/gateway-secrets.json"
else
  install -o openclaw-gateway -g openclaw-gateway -m 600 "$gateway_secrets_source" "$config_root/gateway-secrets.json"
fi

systemctl daemon-reload
printf '%s\n' 'PUBLIC_INSTALL_PASS: files installed; services were not enabled or started'
printf '%s\n' "PUBLIC_INSTALL_NEXT: validate $config_root/openclaw.json, then run the host activation checks and start the units"
