#!/usr/bin/env bash
set -u -o pipefail

usage() {
  printf '%s\n' "usage: $0 [--dry-run] <registry-entries-dir> <flow-id> <expected-revision> <resume-token> <approval-identity>" >&2
  exit 2
}

dry_run=false
if [[ "${1:-}" == "--dry-run" ]]; then dry_run=true; shift; fi
[[ $# -eq 5 ]] || usage
registry_dir="$(realpath -m "$1")"
flow_id="$2"
expected_revision="$3"
resume_token="$4"
approval_identity="$5"
[[ "$flow_id" =~ ^[A-Za-z0-9-]{16,64}$ ]] || { printf '%s\n' 'BLOCKED_RESUME: invalid flow id' >&2; exit 2; }
[[ "$expected_revision" =~ ^[0-9]+$ ]] || { printf '%s\n' 'BLOCKED_RESUME: expected revision must be non-negative integer' >&2; exit 2; }
[[ -n "$resume_token" ]] || { printf '%s\n' 'BLOCKED_RESUME: resume token required' >&2; exit 2; }
[[ -n "$approval_identity" ]] || { printf '%s\n' 'BLOCKED_RESUME: approval identity required' >&2; exit 2; }
[[ -d "$registry_dir" ]] || { printf '%s\n' 'BLOCKED_RESUME: registry directory missing' >&2; exit 2; }

record=""
while IFS= read -r candidate; do
  [[ "$(jq -r '.flowId // empty' "$candidate")" == "$flow_id" ]] && { record="$candidate"; break; }
done < <(find "$registry_dir" -mindepth 2 -maxdepth 2 -type f -name record.json -print)
[[ -n "$record" ]] || { printf '%s\n' 'BLOCKED_RESUME: no bound registry record for flow' >&2; exit 2; }
[[ "$(jq -r '.status // empty' "$record")" == "BOUND" ]] || { printf '%s\n' 'BLOCKED_RESUME: registry record is not BOUND' >&2; exit 2; }

flow_json="$(openclaw tasks flow show "$flow_id" --json)" || { printf '%s\n' 'BLOCKED_RESUME: flow lookup failed' >&2; exit 2; }
actual_revision="$(jq -r '.revision // -1' <<<"$flow_json")"
actual_status="$(jq -r '.status // empty' <<<"$flow_json")"
owner_key="$(jq -r '.ownerKey // empty' <<<"$flow_json")"
record_owner="$(jq -r '.ownerKey // empty' "$record")"
[[ "$actual_revision" == "$expected_revision" ]] || { printf '%s\n' 'BLOCKED_RESUME: revision mismatch' >&2; exit 1; }
[[ "$actual_status" == "queued" || "$actual_status" == "waiting" || "$actual_status" == "blocked" ]] || { printf '%s\n' "BLOCKED_RESUME: status $actual_status is not resumable" >&2; exit 1; }
if [[ -n "$record_owner" && "$record_owner" != "$owner_key" ]]; then
  printf '%s\n' 'BLOCKED_RESUME: owner context mismatch' >&2
  exit 1
fi
[[ -n "$record_owner" && -n "$owner_key" ]] || { printf '%s\n' 'BLOCKED_RESUME: owner context missing' >&2; exit 1; }

request_id="$(jq -r '.requestId' "$record")"
params="$(jq -nc --arg flowId "$flow_id" --arg token "$resume_token" --arg requestId "$request_id" --arg approvalIdentity "$approval_identity" --argjson revision "$expected_revision" '{name:"lobster",args:{action:"resume",flowId:$flowId,flowExpectedRevision:$revision,token:$token,approve:true,requestId:$requestId,approvalIdentity:$approvalIdentity},idempotencyKey:("explicit-resume-" + $flowId + "-" + ($revision|tostring))}')"
if [[ "$dry_run" == true ]]; then
  jq -n --arg flowId "$flow_id" --arg requestId "$request_id" --arg status "$actual_status" --arg ownerKey "$owner_key" --argjson revision "$expected_revision" '{status:"DRY_RUN_PASS",flowId:$flowId,requestId:$requestId,ownerKey:$ownerKey,flowStatus:$status,expectedRevision:$revision,mutationCount:0}'
  exit 0
fi
openclaw gateway call tools.invoke --json --timeout 120000 --params "$params"
