#!/usr/bin/env bash
set -euo pipefail
usage() {
  printf '%s\n' 'usage: sudo bash deployment/activate-public-package.sh <runtime-source> <source-config> <approver-id> <gateway-secrets.json>' >&2
  exit 2
}
[[ $# -eq 4 ]] || usage
[[ "$(id -u)" == 0 ]] || { printf '%s\n' 'PUBLIC_ACTIVATION_BLOCKED: root is required; run through sudo' >&2; exit 2; }
package_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
workspace_root="${OPENCLAW_WORKSPACE_INSTALL_ROOT:-/opt/openclaw-workspace}"
previous_pid="$(systemctl show -p MainPID --value openclaw-gateway.service 2>/dev/null || true)"
previous_started="$(systemctl show -p ExecMainStartTimestamp --value openclaw-gateway.service 2>/dev/null || true)"
if [[ -e "$workspace_root" ]]; then
  [[ -f "$workspace_root/PUBLIC_PACKAGE_MANIFEST.json" ]] || { printf '%s\n' 'PUBLIC_ACTIVATION_BLOCKED: existing workspace is not a managed public package' >&2; exit 2; }
  install_mode=refresh
else
  install_mode=apply
fi
OPENCLAW_PUBLIC_INSTALL_MODE="$install_mode" bash "$package_root/deployment/install-public-package.sh" "$@"
systemctl daemon-reload
if [[ "$install_mode" == refresh ]]; then
  systemctl restart openclaw-broker.service
  systemctl restart openclaw-gateway.service
else
  systemctl enable --now openclaw-broker.service
  systemctl enable --now openclaw-gateway.service
fi
# Idempotent either way: enabling an already-enabled timer is a no-op. The
# oneshot .service is never enabled/started directly — only the .timer is,
# so it runs on schedule instead of once immediately.
systemctl enable --now openclaw-escalation-batch.timer
systemctl is-active --quiet openclaw-broker.service
systemctl is-active --quiet openclaw-gateway.service
systemctl is-active --quiet openclaw-escalation-batch.timer
active_pid="$(systemctl show -p MainPID --value openclaw-gateway.service)"
active_started="$(systemctl show -p ExecMainStartTimestamp --value openclaw-gateway.service)"
[[ -n "$active_pid" && "$active_pid" != 0 && -n "$active_started" ]] || { printf '%s\n' 'PUBLIC_ACTIVATION_BLOCKED: Gateway did not become active' >&2; exit 2; }
if [[ "$install_mode" == refresh && -n "$previous_pid" && "$previous_pid" != 0 && -n "$previous_started" ]]; then
  [[ "$active_pid" != "$previous_pid" || "$active_started" != "$previous_started" ]] || { printf '%s\n' 'PUBLIC_ACTIVATION_BLOCKED: Gateway process did not restart' >&2; exit 2; }
fi
printf 'PUBLIC_ACTIVATION_PASS: mode=%s mainPid=%s started=%s\n' "$install_mode" "$active_pid" "$active_started"
