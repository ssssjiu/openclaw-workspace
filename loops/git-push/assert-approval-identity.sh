#!/usr/bin/env bash
set -u -o pipefail

if [[ $# -ne 1 ]]; then printf 'usage: %s <run-dir>\n' "$0" >&2; exit 2; fi
run_dir="$(realpath "$1")"
criteria="$(cd "$(dirname "$0")" && pwd)/criteria.json"
required="$(jq -r '.requiredApprover // empty' "$criteria")"
raw="$(printenv LOBSTER_APPROVAL_APPROVED_BY 2>/dev/null || true)"
approval_id="$(printenv OPENCLAW_APPROVAL_CAPABILITY_FILE 2>/dev/null || true)"
flow_id="$(printenv OPENCLAW_APPROVAL_FLOW_ID 2>/dev/null || true)"
canonical="$(printf '%s' "$raw" | sed -E 's/^Chat approval \((discord:[0-9]+)\)$/\1/')"
[[ "$canonical" == "$required" && -n "$approval_id" && -n "$flow_id" ]] || { printf '%s\n' 'BLOCKED_IDENTITY: invalid Gateway-authenticated push approver' >&2; exit 2; }
scope_sha="$(jq -cS '{adapter,repository,remote,remoteUrl,branch,commit,force,destinationClass}' "$run_dir/preflight.json" | sha256sum | awk '{print $1}')"
payload="$(jq -cn --arg approvalId "$approval_id" --arg flowId "$flow_id" --arg subject "$canonical" --arg raw "$raw" --arg scopeSha256 "$scope_sha" '{approvalId:$approvalId,flowId:$flowId,subject:$subject,rawResolvedBy:$raw,adapter:"git-push",destinationClass:"personal",scopeSha256:$scopeSha256,source:"gateway_verified"}')"
assertion_sha="$(printf '%s' "$payload" | sha256sum | awk '{print $1}')"
jq -n --arg subject "$canonical" --arg approvalId "$approval_id" --arg flowId "$flow_id" --arg payload "$payload" --arg assertionSha256 "$assertion_sha" '{schemaVersion:1,status:"IDENTITY_PASS",source:"gateway_verified",subject:$subject,approvalId:$approvalId,flowId:$flowId,assertionPayload:$payload,assertionSha256:$assertionSha256}' > "$run_dir/identity.json"
