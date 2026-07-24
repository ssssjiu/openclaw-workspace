#!/usr/bin/env bash
set -u -o pipefail

usage() {
  printf '%s\n' "usage: $0 <acquire|release|inspect> <registry-dir> <request-id> [flow-id] [run-id]" >&2
  exit 2
}

[[ $# -ge 3 && $# -le 5 ]] || usage
action="$1"
registry_dir="$(realpath -m "$2")"
request_id="$3"
flow_id="${4:-}"
run_id="${5:-}"
[[ "$request_id" =~ ^[A-Za-z0-9._:-]{1,256}$ ]] || { printf '%s\n' 'BLOCKED_REQUEST_ID: invalid request id' >&2; exit 2; }
entry="$registry_dir/$request_id"

case "$action" in
  acquire)
    mkdir -p "$registry_dir"
    if mkdir "$entry" 2>/dev/null; then
      jq -n --arg requestId "$request_id" --arg flowId "$flow_id" --arg runId "$run_id" --arg acquiredAt "$(date --iso-8601=seconds)" \
        '{status:"ACQUIRED",requestId:$requestId,flowId:$flowId,runId:$runId,acquiredAt:$acquiredAt}' > "$entry/record.json"
      cat "$entry/record.json"
      exit 0
    fi
    if [[ -f "$entry/record.json" ]]; then
      jq '. + {status:"BLOCKED_DUPLICATE"}' "$entry/record.json"
    else
      jq -n --arg requestId "$request_id" '{status:"BLOCKED_DUPLICATE",requestId:$requestId,reason:"request reservation exists but metadata is not committed yet"}'
    fi
    exit 1
    ;;
  release)
    [[ -f "$entry/record.json" ]] || { printf '%s\n' 'BLOCKED_REQUEST_ID: registry entry missing' >&2; exit 2; }
    jq --arg releasedAt "$(date --iso-8601=seconds)" '. + {status:"RELEASED",releasedAt:$releasedAt}' "$entry/record.json" > "$entry/record.json.tmp"
    mv "$entry/record.json.tmp" "$entry/record.json"
    cat "$entry/record.json"
    ;;
  inspect)
    [[ -f "$entry/record.json" ]] || { printf '%s\n' 'NOT_FOUND' >&2; exit 1; }
    cat "$entry/record.json"
    ;;
  *) usage ;;
esac
