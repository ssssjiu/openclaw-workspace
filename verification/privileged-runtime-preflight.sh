#!/usr/bin/env bash
set -u -o pipefail

failures=()
config_root="${OPENCLAW_CONFIG_ROOT:-/etc/openclaw}"
config_file="$config_root/openclaw.json"
secret_file="$config_root/gateway-secrets.json"
[[ -s "$config_file" ]] || failures+=("missing-gateway-config:$config_file")
if [[ ! -s "$secret_file" ]]; then
  failures+=("missing-gateway-secrets:$secret_file")
else
  secret_mode="$(stat -c '%a' "$secret_file" 2>/dev/null || true)"
  secret_owner_group="$(stat -c '%U:%G' "$secret_file" 2>/dev/null || true)"
  [[ "$secret_owner_group" == "openclaw-gateway:openclaw-gateway" ]] || failures+=("gateway-secrets-owner:$secret_owner_group")
  [[ "$secret_mode" == 600 ]] || failures+=("gateway-secrets-mode:$secret_mode")
fi
if [[ -s "$config_file" ]]; then
  config_mode="$(stat -c '%a' "$config_file" 2>/dev/null || true)"
  config_owner_group="$(stat -c '%U:%G' "$config_file" 2>/dev/null || true)"
  [[ "$config_owner_group" == "root:openclaw-gateway" ]] || failures+=("gateway-config-owner:$config_owner_group")
  [[ "$config_mode" == 640 ]] || failures+=("gateway-config-mode:$config_mode")
  jq -e '.gateway.mode == "local"' "$config_file" >/dev/null 2>&1 || failures+=("gateway-config-mode-missing-or-invalid")
fi
require_user() {
  local user="$1"
  id "$user" >/dev/null 2>&1 || failures+=("missing-user:$user")
  [[ "$(getent passwd "$user" | cut -d: -f7)" == /usr/sbin/nologin ]] || failures+=("login-shell:$user")
}
require_dir() {
  local path="$1" owner="$2" expected_mode="${3:-700}" mode
  [[ -d "$path" ]] || { failures+=("missing-dir:$path"); return; }
  mode="$(stat -c '%a' "$path" 2>/dev/null || true)"
  [[ "$(stat -c '%U:%G' "$path" 2>/dev/null || true)" == "$owner" ]] || failures+=("owner:$path")
  [[ "$mode" == "$expected_mode" ]] || failures+=("mode:$path:$mode")
}

require_user openclaw-gateway
require_user openclaw-broker
require_dir /var/lib/openclaw-gateway openclaw-gateway:openclaw-gateway 700
# The broker writes capability files and the isolated Gateway mutation child
# consumes them, so the directory is intentionally shared by the broker owner
# and the Gateway group. The files themselves are created with mode 0660.
require_dir /var/lib/openclaw-broker openclaw-broker:openclaw-gateway 750
require_dir /var/lib/openclaw-broker/capabilities openclaw-broker:openclaw-gateway 750

gateway_unit="/etc/systemd/system/openclaw-gateway.service"
if [[ ! -f "$gateway_unit" ]]; then
  failures+=("missing-gateway-unit")
else
  rg -q '^Environment=OPENCLAW_BROKER_SOCKET=/run/openclaw-broker/broker\.sock$' "$gateway_unit" || failures+=("gateway-missing-broker-socket-env")
  rg -q '^Environment=OPENCLAW_APPROVAL_CAPABILITY_ROOT=/var/lib/openclaw-broker/capabilities$' "$gateway_unit" || failures+=("gateway-missing-capability-root-env")
  if systemctl is-active --quiet openclaw-gateway.service 2>/dev/null; then
    gateway_user="$(systemctl show openclaw-gateway.service -p User --value 2>/dev/null || true)"
    [[ "$gateway_user" == openclaw-gateway ]] || failures+=("gateway-not-isolated:$gateway_user")
  else
    failures+=("privileged-gateway-not-active")
  fi
fi

if systemctl --user is-active --quiet openclaw-gateway.service 2>/dev/null; then
  failures+=("user-gateway-active; migrate-to-privileged-gateway")
fi

if (( ${#failures[@]} )); then
  printf '%s\n' 'PRIVILEGED_RUNTIME_PREFLIGHT_BLOCKED'
  printf ' - %s\n' "${failures[@]}"
  exit 2
fi

printf '%s\n' 'PRIVILEGED_RUNTIME_PREFLIGHT_PASS'
printf '%s\n' 'NOTE: Gateway migration and broker daemon installation remain explicit host operations.'
