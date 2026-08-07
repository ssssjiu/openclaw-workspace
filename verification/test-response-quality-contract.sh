#!/usr/bin/env bash
set -u -o pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
schema="$root/contracts/response-quality.schema.json"
jq -e 'type=="object" and ((.required|index("status")) != null) and ((.properties.status.enum|index("NEEDS_WORK")) != null)' "$schema" >/dev/null || {
  printf '%s\n' 'RESPONSE_CONTRACT_BLOCKED: schema invalid' >&2
  exit 2
}

valid='{"status":"PASS","responseType":"direct-answer","answer":"verified","evidence":[],"assumptions":[],"approvalRequired":false}'
jq -e 'type=="object" and .status=="PASS" and .responseType=="direct-answer" and (.approvalRequired|type=="boolean")' <<<"$valid" >/dev/null || {
  printf '%s\n' 'RESPONSE_CONTRACT_BLOCKED: valid packet rejected' >&2
  exit 2
}

quoted='"{\\"status\\":\\"PASS\\"}"'
if jq -e 'type=="object"' <<<"$quoted" >/dev/null 2>&1; then
  printf '%s\n' 'RESPONSE_CONTRACT_BLOCKED: quoted JSON was accepted' >&2
  exit 2
fi

printf '%s\n' 'RESPONSE_QUALITY_CONTRACT_PASS'
