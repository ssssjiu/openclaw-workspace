#!/usr/bin/env bash
set -u -o pipefail

usage() {
  printf '%s\n' 'usage: activate-privileged-runtime.sh <public-workspace> <runtime-source> <source-config>' >&2
  exit 2
}

[[ $# -eq 3 ]] || usage
[[ "$(id -u)" == 0 ]] || {
  printf '%s\n' 'ACTIVATION_BLOCKED: root is required; run through sudo' >&2
  exit 2
}

script_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
workspace_source="$(realpath "$1")"
runtime_source="$(realpath "$2")"
source_config="$(realpath "$3")"
config_root="${OPENCLAW_CONFIG_ROOT:-/etc/openclaw}"
workspace_install_root="${OPENCLAW_WORKSPACE_INSTALL_ROOT:-/opt/openclaw-workspace}"
runtime_install_root="${OPENCLAW_RUNTIME_INSTALL_ROOT:-/opt/openclaw-runtime}"
config_target="$config_root/openclaw.json"
previous_pid="$(systemctl show -p MainPID --value openclaw-gateway.service 2>/dev/null || true)"
previous_started="$(systemctl show -p ExecMainStartTimestamp --value openclaw-gateway.service 2>/dev/null || true)"

[[ -f "$workspace_source/PUBLIC_PACKAGE_MANIFEST.json" ]] || {
  printf '%s\n' 'ACTIVATION_BLOCKED: workspace is not a sanitized public package' >&2
  exit 2
}
[[ ! -e "$workspace_source/.git" && ! -e "$workspace_source/config/runtime.json" ]] || {
  printf '%s\n' 'ACTIVATION_BLOCKED: private repository/config leaked into workspace package' >&2
  exit 2
}
[[ -f "$source_config" ]] || {
  printf '%s\n' 'ACTIVATION_BLOCKED: source config is missing' >&2
  exit 2
}
bash "$script_root/verification/check-runtime-integrity.sh" "$runtime_source" >/dev/null || exit $?

# The switch is local-only. No Discord message, commit, push, deployment, or
# credential operation is performed by this script.
systemctl stop openclaw-gateway.service 2>/dev/null || true
bash "$script_root/deployment/install-privileged-runtime.sh" --refresh "$workspace_source" "$runtime_source" || {
  printf '%s\n' 'ACTIVATION_BLOCKED: privileged runtime refresh failed; refusing to continue' >&2
  exit 2
}

cfg_tmp="$(mktemp /tmp/openclaw-activated-config.XXXXXX.json)"
approver_tmp="$(mktemp /tmp/openclaw-approver.XXXXXX.env)"
trap 'rm -f -- "$cfg_tmp" "$approver_tmp"' EXIT
bash "$script_root/deployment/render-gateway-config.sh" \
  "$source_config" \
  "$cfg_tmp" \
  "$workspace_install_root" \
  "$workspace_install_root" \
  "$config_root"
jq empty "$cfg_tmp" >/dev/null || {
  printf '%s\n' 'ACTIVATION_BLOCKED: rendered config is invalid' >&2
  exit 2
}
install -o root -g openclaw-gateway -m 640 "$cfg_tmp" "$config_target"
approver_id="$(jq -r '.approver // .channels.discord.execApprovals.approvers[0] // empty' "$cfg_tmp")"
if [[ "$approver_id" =~ ^[0-9]+$ ]]; then
  approver_id="discord:$approver_id"
fi
[[ "$approver_id" =~ ^discord:[0-9]+$ ]] || {
  printf '%s\n' 'ACTIVATION_BLOCKED: rendered config has no valid Discord approver identity' >&2
  exit 2
}
printf 'OPENCLAW_APPROVER_ID=%s\n' "$approver_id" > "$approver_tmp"
install -o root -g openclaw-gateway -m 640 "$approver_tmp" "$config_root/approver.env"
install -d -o openclaw-broker -g openclaw-gateway -m 750 \
  /var/lib/openclaw-broker /var/lib/openclaw-broker/capabilities /var/lib/openclaw-broker/capabilities/consumed

systemctl daemon-reload
systemctl restart openclaw-broker.service
systemctl restart openclaw-gateway.service

bash "$script_root/verification/privileged-runtime-preflight.sh"
bash "$script_root/verification/check-runtime-integrity.sh" "$runtime_install_root/openclaw"
systemctl is-active --quiet openclaw-broker.service
systemctl is-active --quiet openclaw-gateway.service
active_pid="$(systemctl show -p MainPID --value openclaw-gateway.service)"
active_started="$(systemctl show -p ExecMainStartTimestamp --value openclaw-gateway.service)"
active_checker_hash="$(sha256sum "$workspace_install_root/verification/check-live-research-capability.sh" | awk '{print $1}')"
expected_checker_hash="$(sha256sum "$workspace_source/verification/check-live-research-capability.sh" | awk '{print $1}')"
[[ "$active_checker_hash" == "$expected_checker_hash" ]] || {
  printf '%s\n' 'ACTIVATION_BLOCKED: installed capability checker differs from package' >&2
  exit 2
}
if [[ -n "$previous_pid" && "$previous_pid" != "0" && -n "$previous_started" ]]; then
  [[ "$active_pid" != "$previous_pid" || "$active_started" != "$previous_started" ]] || {
    printf '%s\n' 'ACTIVATION_BLOCKED: Gateway process did not restart' >&2
    exit 2
  }
fi
printf 'PRIVILEGED_RUNTIME_ACTIVE: mainPid=%s started=%s checkerSha256=%s\n' \
  "$active_pid" "$active_started" "$active_checker_hash"
printf '%s\n' 'PRIVILEGED_RUNTIME_ACTIVATION_PASS'
