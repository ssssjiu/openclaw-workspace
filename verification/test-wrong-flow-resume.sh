#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d /tmp/openclaw-wrong-flow.XXXXXX)"
trap 'rm -rf "$tmp"' EXIT
criteria="$tmp/criteria.json"
identity="$tmp/identity.json"
jq -n '{requiredApprover:"discord:334304017289314307"}' > "$criteria"
payload="$(jq -cn '{source:"gateway_verified",subject:"discord:334304017289314307",approvalId:"approval-negative",flowId:"approved-flow"}')"
sha="$(printf '%s' "$payload" | sha256sum | awk '{print $1}')"
jq -n --arg payload "$payload" --arg sha "$sha" '{schemaVersion:1,status:"IDENTITY_PASS",source:"gateway_verified",subject:"discord:334304017289314307",approvalId:"approval-negative",flowId:"approved-flow",assertionPayload:$payload,assertionSha256:$sha}' > "$identity"
if bash "$root/contracts/validate-approval-identity.sh" "$identity" "$criteria" "different-flow" >/dev/null 2>&1; then
  printf '%s\n' 'WRONG_FLOW_REGRESSION_FAIL'
  exit 1
fi
printf '%s\n' 'WRONG_FLOW_REGRESSION_PASS'
