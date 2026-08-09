#!/usr/bin/env bash
set -u -o pipefail
base="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
criteria="$base/m3-criteria.json"
packet="$(cat)"
run_dir="$(printf '%s' "$packet" | jq -r '.runDir // empty')"
required="$(jq -r .requiredApprover "$criteria")"
raw="${LOBSTER_APPROVAL_APPROVED_BY:-}"
approval_id="${OPENCLAW_APPROVAL_CAPABILITY_FILE:-}"
flow_id="${OPENCLAW_APPROVAL_FLOW_ID:-}"
[[ -n "$run_dir" && -d "$run_dir" && -n "$raw" && -n "$approval_id" && -n "$flow_id" ]] || { printf '%s\n' 'BLOCKED_IDENTITY: incomplete runtime evidence' >&2; exit 2; }
canonical="$raw"
if [[ "$raw" =~ ^Chat\ approval\ \((discord:[0-9]+)\)$ ]]; then canonical="${BASH_REMATCH[1]}"; fi
[[ "$canonical" == "$required" ]] || { printf '%s\n' 'BLOCKED_IDENTITY: approver mismatch' >&2; exit 2; }
scope_material="$(printf '%s' "$packet" | jq -cS 'if (.adapter=="repository-file-change" and (.repository|type)=="string" and (.patchSha256|type)=="string" and (.implementationManifestSha256|type)=="string" and (.changedFiles|type)=="array") then {adapter,repository,patchSha256,implementationManifestSha256,changedFiles} else empty end')"
[[ -n "$scope_material" ]] || { printf '%s\n' 'BLOCKED_IDENTITY: approval scope unavailable' >&2; exit 2; }
scope_sha="$(printf '%s' "$scope_material" | sha256sum | awk '{print $1}')"
payload="$(printf '%s' "$packet" | jq -cS --arg approvalId "$approval_id" --arg flowId "$flow_id" --arg subject "$canonical" --arg raw "$raw" --arg runDir "$run_dir" --arg scopeSha256 "$scope_sha" '{adapter,repository,patchSha256,implementationManifestSha256,changedFiles,approvalId:$approvalId,flowId:$flowId,subject:$subject,rawResolvedBy:$raw,runDir:$runDir,scopeSha256:$scopeSha256,source:"gateway_verified"}')"
sha="$(printf '%s' "$payload" | sha256sum | awk '{print $1}')"
jq -n --arg subject "$canonical" --arg approvalId "$approval_id" --arg flowId "$flow_id" --arg payload "$payload" --arg sha "$sha" '{schemaVersion:1,status:"IDENTITY_PASS",source:"gateway_verified",subject:$subject,approvalId:$approvalId,flowId:$flowId,assertionPayload:$payload,assertionSha256:$sha}' > "$run_dir/identity.json"
jq . "$run_dir/identity.json"
