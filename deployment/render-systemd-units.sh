#!/usr/bin/env bash
set -u -o pipefail
[[ $# -eq 9 ]] || { printf 'usage: %s <template-dir> <output-dir> <workspace-root> <runtime-root> <config-root> <gateway-state-root> <broker-state-root> <broker-socket> <broker-run-root>\n' "$0" >&2; exit 2; }
template_dir="$(realpath "$1")"
output_dir="$(realpath -m "$2")"
workspace_root="$3"
runtime_root="$4"
config_root="$5"
gateway_state_root="$6"
broker_state_root="$7"
broker_socket="$8"
mkdir -p "$output_dir"
broker_run_root="$9"
broker_runtime_dir="${broker_run_root#/run/}"
[[ "$broker_run_root" == /run/* && "$broker_runtime_dir" != */* && -n "$broker_runtime_dir" ]] || { printf '%s\n' 'UNIT_RENDER_BLOCKED: broker run root must be a direct /run child' >&2; exit 2; }
for value in "$workspace_root" "$runtime_root" "$config_root" "$gateway_state_root" "$broker_state_root" "$broker_socket" "$broker_run_root"; do
  [[ "$value" == /* && "$value" != / && "$value" != *$'\n'* ]] || { printf '%s\n' 'UNIT_RENDER_BLOCKED: paths must be absolute, non-root paths' >&2; exit 2; }
done
for unit in openclaw-broker.service openclaw-gateway.service openclaw-escalation-batch.service openclaw-escalation-batch.timer; do
  awk -v workspace="$workspace_root" -v runtime="$runtime_root" -v config="$config_root" \
      -v gateway_state="$gateway_state_root" -v broker_state="$broker_state_root" \
      -v socket="$broker_socket" -v broker_run="$broker_run_root" -v broker_runtime="$broker_runtime_dir" \
      '{gsub(/@WORKSPACE_ROOT@/, workspace); gsub(/@RUNTIME_ROOT@/, runtime); gsub(/@CONFIG_ROOT@/, config); gsub(/@GATEWAY_STATE_ROOT@/, gateway_state); gsub(/@BROKER_STATE_ROOT@/, broker_state); gsub(/@BROKER_SOCKET@/, socket); gsub(/@BROKER_RUN_ROOT@/, broker_run); gsub(/@BROKER_RUNTIME_DIR@/, broker_runtime); print}' \
      "$template_dir/$unit.example" > "$output_dir/$unit"
done
printf '%s\n' 'SYSTEMD_UNIT_RENDER_PASS'
