#!/usr/bin/env bash
set -u -o pipefail
workspace_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
criteria="$workspace_root/loops/l3-demo/criteria.json"
approved_by="${LOBSTER_APPROVAL_APPROVED_BY:-}"
approval_id="${LOBSTER_APPROVAL_ID:-}"
flow_id="${LOBSTER_APPROVAL_FLOW_ID:-}"
packet="$(cat)"
run_id="$(printf '%s' "$packet" | jq -r '.runId // empty')"
run_dir="$workspace_root/loops/l3-demo/runs/$run_id"
required="$(jq -r '.requiredApprover // empty' "$criteria")"
if [[ -z "$required" ]]; then
  printf '%s\n' 'BLOCKED_IDENTITY: requiredApprover missing from criteria' >&2
  exit 2
fi
if [[ -z "$approved_by" ]]; then
  printf '%s\n' 'BLOCKED_IDENTITY: LOBSTER_APPROVAL_APPROVED_BY was not supplied by the approval runtime' >&2
  exit 2
fi
if [[ -z "$approval_id" || -z "$flow_id" || -z "$run_id" || ! -d "$run_dir" ]]; then
  printf '%s\n' 'BLOCKED_IDENTITY: runtime approval evidence is incomplete (approval id, flow id, or packet run missing)' >&2
  exit 2
fi
canonical="$approved_by"
if [[ "$approved_by" =~ ^Chat\ approval\ \((discord:[0-9]+)\)$ ]]; then
  canonical="${BASH_REMATCH[1]}"
fi
if [[ "$canonical" != "$required" ]]; then
  printf 'BLOCKED_IDENTITY: approver %s (canonical: %s) does not match required identity %s\n' "$approved_by" "$canonical" "$required" >&2
  exit 2
fi
scope_material="$(jq -cS 'if (.taskId|type)=="string" and (.target|type)=="string" and (.criteriaSha256|type)=="string" and (.workflowSha256|type)=="string" and (.preflightSha256|type)=="string" and (.implementationManifestSha256|type)=="string" and (.expectedBaseline|type)=="string" and (.plannedChange|type)=="string" then {taskId,target,criteriaSha256,workflowSha256,preflightSha256,implementationManifestSha256,expectedBaseline,plannedChange} else empty end' "$run_dir/preflight.json" 2>/dev/null || true)"
[[ -n "$scope_material" ]] || { printf '%s\n' 'BLOCKED_IDENTITY: approval scope unavailable' >&2; exit 2; }
scope_sha="$(printf '%s' "$scope_material" | sha256sum | awk '{print $1}')"
assertion_payload="$(jq -cn --arg approvalId "$approval_id" --arg flowId "$flow_id" --arg subject "$canonical" --arg rawResolvedBy "$approved_by" --arg runId "$run_id" --arg scopeSha256 "$scope_sha" '{approvalId:$approvalId,flowId:$flowId,subject:$subject,rawResolvedBy:$rawResolvedBy,runId:$runId,scopeSha256:$scopeSha256,source:"gateway_verified"}')"
assertion_sha="$(printf '%s' "$assertion_payload" | sha256sum | awk '{print $1}')"
jq -n --arg subject "$canonical" --arg approvalId "$approval_id" --arg flowId "$flow_id" --arg assertionPayload "$assertion_payload" --arg assertionSha256 "$assertion_sha" --arg rawResolvedBy "$approved_by" '{schemaVersion:1,status:"IDENTITY_PASS",source:"gateway_verified",subject:$subject,approvalId:$approvalId,flowId:$flowId,assertionPayload:$assertionPayload,assertionSha256:$assertionSha256,rawResolvedBy:$rawResolvedBy}' > "$run_dir/identity.json"
jq -n --arg requiredApprover "$required" --arg approvedBy "$canonical" --arg rawApprovedBy "$approved_by" --arg approvalId "$approval_id" --arg flowId "$flow_id" '{status:"IDENTITY_PASS",requiredApprover:$requiredApprover,approvedBy:$approvedBy,rawApprovedBy:$rawApprovedBy,approvalId:$approvalId,flowId:$flowId,checks:[{criterion:"approval identity matches required approver",result:"pass"},{criterion:"gateway approval evidence persisted",result:"pass"}],requiredFixes:[],summary:"Approval identity was supplied by the Gateway runtime and matched the exact contract after strict runtime-envelope normalization."}'
