#!/usr/bin/env bash
set -u -o pipefail
[[ $# -eq 1 ]] || exit 2
run_dir="$(realpath "$1")"; criteria="$(cd "$(dirname "$0")" && pwd)/criteria.json"; required="$(jq -r .requiredApprover "$criteria")"
raw="$(printenv LOBSTER_APPROVAL_APPROVED_BY 2>/dev/null || true)"; approval_id="$(printenv LOBSTER_APPROVAL_ID 2>/dev/null || true)"; flow_id="$(printenv LOBSTER_APPROVAL_FLOW_ID 2>/dev/null || true)"
subject="$(printf '%s' "$raw" | sed -E 's/^Chat approval \((discord:[0-9]+)\)$/\1/')"
[[ "$subject" == "$required" && -n "$approval_id" && -n "$flow_id" ]] || { echo 'BLOCKED_IDENTITY' >&2; exit 2; }
scope_sha="$(jq -cS '{adapter,repository,remoteUrl,headBranch,baseBranch,commit,title,bodySha256,merge}' "$run_dir/preflight.json" | sha256sum | awk '{print $1}')"
payload="$(jq -cn --arg approvalId "$approval_id" --arg flowId "$flow_id" --arg subject "$subject" --arg raw "$raw" --arg scopeSha "$scope_sha" '{approvalId:$approvalId,flowId:$flowId,subject:$subject,rawResolvedBy:$raw,adapter:"pull-request",destinationClass:"personal",scopeSha256:$scopeSha,source:"gateway_verified"}')"
sha="$(printf '%s' "$payload" | sha256sum | awk '{print $1}')"
jq -n --arg subject "$subject" --arg approvalId "$approval_id" --arg flowId "$flow_id" --arg payload "$payload" --arg sha "$sha" '{schemaVersion:1,status:"IDENTITY_PASS",source:"gateway_verified",subject:$subject,approvalId:$approvalId,flowId:$flowId,assertionPayload:$payload,assertionSha256:$sha}' > "$run_dir/identity.json"
