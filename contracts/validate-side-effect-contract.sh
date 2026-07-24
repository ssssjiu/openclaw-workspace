#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 1 ]]; then printf 'usage: %s <contract-name>\n' "$0" >&2; exit 2; fi
name="$1"
file="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/side-effect-contracts.json"
jq -e --arg name "$name" '.contracts[$name] and (.contracts[$name].scope|type=="string") and (.contracts[$name].approval|type=="string") and (.contracts[$name].rollback|type=="string") and (.contracts[$name].verifier|type=="string")' "$file" >/dev/null || {
  printf 'BLOCKED_CONTRACT: unknown or incomplete side-effect contract: %s\n' "$name" >&2
  exit 2
}
jq --arg name "$name" '.contracts[$name] | {status:"CONTRACT_VALID",contract:$name,scope,approval,rollback,verifier,external}' "$file"
