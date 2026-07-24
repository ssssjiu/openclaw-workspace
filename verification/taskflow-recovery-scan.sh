#!/usr/bin/env bash
set -u -o pipefail

usage() {
  printf '%s\n' "usage: $0 <flows.json> <registry-entries-dir>" >&2
  exit 2
}

[[ $# -eq 2 ]] || usage
flows_file="$1"
registry_dir="$(realpath -m "$2")"
[[ -f "$flows_file" ]] || { printf '%s\n' 'BLOCKED_RECOVERY_SCAN: flow inventory missing' >&2; exit 2; }
[[ -d "$registry_dir" ]] || { printf '%s\n' 'BLOCKED_RECOVERY_SCAN: registry directory missing' >&2; exit 2; }
jq -e 'type == "object" and (.flows | type == "array")' "$flows_file" >/dev/null || { printf '%s\n' 'BLOCKED_RECOVERY_SCAN: invalid flow inventory' >&2; exit 2; }

candidates='[]'
while IFS= read -r record; do
  [[ -n "$record" ]] || continue
  request_id="$(jq -r '.requestId // empty' "$record")"
  flow_id="$(jq -r '.flowId // empty' "$record")"
  status="$(jq -r '.status // empty' "$record")"
  [[ "$status" == "BOUND" && -n "$flow_id" ]] || continue
  flow="$(jq -c --arg flowId "$flow_id" '.flows[] | select(.flowId == $flowId)' "$flows_file" | head -n 1)"
  [[ -n "$flow" ]] || continue
  flow_status="$(jq -r '.status // empty' <<<"$flow")"
  case "$flow_status" in
    queued|running|waiting|blocked)
      candidates="$(jq -c --arg requestId "$request_id" --arg recordPath "$record" --argjson flow "$flow" '. + [{requestId:$requestId,recordPath:$recordPath,flow:$flow,recovery:"REQUIRES_EXPLICIT_RESUME"}]' <<<"$candidates")"
      ;;
  esac
done < <(find "$registry_dir" -mindepth 2 -maxdepth 2 -type f -name record.json -print)

jq -n --argjson candidates "$candidates" '{schemaVersion:1,status:(if ($candidates|length)==0 then "PASS" else "RECOVERY_REQUIRED" end),automaticResume:false,candidates:$candidates,mutationCount:0,summary:(if ($candidates|length)==0 then "No recoverable managed-flow candidates found." else "Managed-flow candidates require explicit owner-scoped resume; automatic replay is disabled." end)}'
[[ "$(jq 'length' <<<"$candidates")" -eq 0 ]] || exit 1
