#!/usr/bin/env bash
set -u -o pipefail

usage() {
  printf '%s\n' "usage: $0 <registry-entries-dir> <flow-id> <expected-revision> <request-id> <pipeline> <approval-identity>" >&2
  exit 2
}
[[ $# -eq 6 ]] || usage
registry_dir="$(realpath -m "$1")"
flow_id="$2"
expected_revision="$3"
request_id="$4"
pipeline="$5"
approval_identity="$6"
[[ "$expected_revision" =~ ^[0-9]+$ ]] || { printf '%s\n' 'BLOCKED_RECOVER: invalid revision' >&2; exit 2; }
[[ -n "$approval_identity" ]] || { printf '%s\n' 'BLOCKED_RECOVER: approval identity required' >&2; exit 2; }
record=""
while IFS= read -r candidate; do
  [[ "$(jq -r '.flowId // empty' "$candidate")" == "$flow_id" && "$(jq -r '.requestId // empty' "$candidate")" == "$request_id" ]] && { record="$candidate"; break; }
done < <(find "$registry_dir" -mindepth 2 -maxdepth 2 -type f -name record.json -print)
[[ -n "$record" && "$(jq -r '.status // empty' "$record")" == "BOUND" ]] || { printf '%s\n' 'BLOCKED_RECOVER: bound registry record missing' >&2; exit 2; }
flow_json="$(openclaw tasks flow show "$flow_id" --json)" || exit 2
actual_revision="$(jq -r '.revision // -1' <<<"$flow_json")"
actual_status="$(jq -r '.status // empty' <<<"$flow_json")"
owner_key="$(jq -r '.ownerKey // empty' <<<"$flow_json")"
record_owner="$(jq -r '.ownerKey // empty' "$record")"
[[ "$actual_revision" == "$expected_revision" ]] || { printf '%s\n' 'BLOCKED_RECOVER: revision mismatch' >&2; exit 1; }
recover_kind="$(jq -r '.waitJson.kind // empty' <<<"$flow_json")"
[[ "$actual_status" == "failed" || "$actual_status" == "blocked" || "$actual_status" == "waiting" && "$recover_kind" == "process_recovery" ]] || { printf '%s\n' "BLOCKED_RECOVER: status $actual_status is not recoverable" >&2; exit 1; }
[[ -n "$record_owner" && -n "$owner_key" && "$record_owner" == "$owner_key" ]] || { printf '%s\n' 'BLOCKED_RECOVER: owner context missing or mismatch' >&2; exit 1; }
params="$(jq -nc --arg flowId "$flow_id" --arg requestId "$request_id" --arg pipeline "$pipeline" --arg approvalIdentity "$approval_identity" --argjson revision "$expected_revision" '{name:"lobster",args:{action:"recover",pipeline:$pipeline,cwd:".openclaw/workspace",flowId:$flowId,flowExpectedRevision:$revision,requestId:$requestId,approvalIdentity:$approvalIdentity},idempotencyKey:("explicit-recover-" + $flowId + "-" + ($revision|tostring))}')"
openclaw gateway call tools.invoke --json --timeout 30000 --params "$params"
