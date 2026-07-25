#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d /tmp/openclaw-fake-approval.XXXXXX)"
trap 'rm -rf "$tmp"' EXIT
flow="flow-negative-test"
criteria="$tmp/criteria.json"
identity="$tmp/identity.json"
jq -n '{requiredApprover:"discord:334304017289314307"}' > "$criteria"
payload="$(jq -cn --arg flow "$flow" '{source:"gateway_verified",subject:"discord:999999999999999999",approvalId:"approval-negative",flowId:$flow}')"
sha="$(printf '%s' "$payload" | sha256sum | awk '{print $1}')"
jq -n --arg payload "$payload" --arg sha "$sha" --arg flow "$flow" '{schemaVersion:1,status:"IDENTITY_PASS",source:"gateway_verified",subject:"discord:999999999999999999",approvalId:"approval-negative",flowId:$flow,assertionPayload:$payload,assertionSha256:$sha}' > "$identity"
if bash "$root/contracts/validate-approval-identity.sh" "$identity" "$criteria" "$flow" >/dev/null 2>&1; then
  printf '%s\n' 'FAKE_APPROVAL_REGRESSION_FAIL'
  exit 1
fi
printf '%s\n' 'FAKE_APPROVAL_REGRESSION_PASS'
