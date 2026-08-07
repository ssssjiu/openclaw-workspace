#!/usr/bin/env bash
set -u -o pipefail

config="${1:-/etc/openclaw/openclaw.json}"
runtime="${2:-/opt/openclaw-runtime/openclaw}"
failures=()

[[ -r "$config" ]] || failures+=("config-unreadable:$config")
if [[ -r "$config" ]]; then
  jq empty "$config" >/dev/null 2>&1 || failures+=("config-invalid-json")
  jq -e '
    (.channels.discord.execApprovals.enabled == true or
     .channels.discord.execApprovals.enabled == "auto") and
    ((.channels.discord.execApprovals.approvers // []) | length > 0) and
    ((.channels.discord.execApprovals.target // "dm") as $target |
      (["dm","channel","both"] | index($target) != null))
  ' "$config" >/dev/null 2>&1 || failures+=("discord-exec-approval-config-incomplete")
  jq -e '
    .tools.exec.host == "gateway" and
    .tools.exec.ask == "always"
  ' "$config" >/dev/null 2>&1 || failures+=("exec-approval-policy-incomplete")
  jq -e '((.channels.discord.execApprovals.approvers // []) | all(test("^[0-9]{15,25}$")))' \
    "$config" >/dev/null 2>&1 || failures+=("discord-approver-id-invalid")
  jq -e 'has("pluginApprovals") or has("discordApprovals")' "$config" >/dev/null 2>&1 &&
    failures+=("legacy-approval-key-present")
fi

if [[ -x "$(dirname "$0")/check-runtime-integrity.sh" ]]; then
  "$(dirname "$0")/check-runtime-integrity.sh" "$runtime" >/dev/null 2>&1 || failures+=("runtime-integrity")
fi

if ((${#failures[@]})); then
  printf '%s\n' 'OFFICIAL_DISCORD_EXEC_PREFLIGHT_BLOCKED'
  printf ' - %s\n' "${failures[@]}"
  exit 2
fi

printf '%s\n' 'OFFICIAL_DISCORD_EXEC_PREFLIGHT_PASS'
printf '%s\n' 'NOTE: this validates configuration and runtime integrity only; it does not send or approve anything.'
