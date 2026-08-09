#!/usr/bin/env bash
set -u -o pipefail
packet="$(cat)"; run_dir="$(realpath "$(printf '%s' "$packet" | jq -r .runDir)")"; required="$(jq -r .requiredApprover "$(dirname "${BASH_SOURCE[0]}")/criteria-amend.json")"; raw="${LOBSTER_APPROVAL_APPROVED_BY:-}"; approval_id="${OPENCLAW_APPROVAL_CAPABILITY_FILE:-}"; flow_id="${OPENCLAW_APPROVAL_FLOW_ID:-}"
canonical="$raw"; if [[ "$raw" =~ ^Chat\ approval\ \((discord:[0-9]+)\)$ ]]; then canonical="${BASH_REMATCH[1]}"; fi
[[ "$canonical" == "$required" && -n "$approval_id" && -n "$flow_id" ]] || { printf '%s\n' 'BLOCKED_IDENTITY: invalid authenticated approver' >&2; exit 2; }
scope_sha="$(jq -cS '{adapter,repository,branch,commitMessage,expectedHeadSha,expectedTreeSha}' "$run_dir/preflight.json" | sha256sum | awk '{print $1}')"
payload="$(jq -cn --arg approvalId "$approval_id" --arg flowId "$flow_id" --arg subject "$canonical" --arg raw "$raw" --arg runDir "$run_dir" --arg scopeSha256 "$scope_sha" '{approvalId:$approvalId,flowId:$flowId,subject:$subject,rawResolvedBy:$raw,runDir:$runDir,adapter:"git-commit-amend",scopeSha256:$scopeSha256,source:"gateway_verified"}')"; sha="$(printf '%s' "$payload" | sha256sum | awk '{print $1}')"
jq -n --arg subject "$canonical" --arg approvalId "$approval_id" --arg flowId "$flow_id" --arg payload "$payload" --arg sha "$sha" '{schemaVersion:1,status:"IDENTITY_PASS",source:"gateway_verified",subject:$subject,approvalId:$approvalId,flowId:$flowId,assertionPayload:$payload,assertionSha256:$sha}' > "$run_dir/identity.json"
