#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
registry="$(mktemp -d /tmp/openclaw-request-registry.XXXXXX)"
trap 'rm -rf "$registry"' EXIT
request_id="duplicate-fixture-20260723"
first="$registry/first.out"
second="$registry/second.out"
second_status=0

bash "$root/taskflow-request-registry.sh" acquire "$registry/entries" "$request_id" flow-first run-first > "$first" || {
  printf '%s\n' 'REQUEST_REGISTRY_BLOCKED: first request was not acquired' >&2
  exit 2
}
bash "$root/taskflow-request-registry.sh" acquire "$registry/entries" "$request_id" flow-second run-second > "$second" 2>&1 || second_status=$?

[[ "$second_status" -eq 1 ]] || { printf '%s\n' 'REQUEST_REGISTRY_BLOCKED: duplicate request was not rejected' >&2; exit 2; }
[[ "$(jq -r '.status' "$first")" == "ACQUIRED" ]] || { printf '%s\n' 'REQUEST_REGISTRY_BLOCKED: first request was not acquired' >&2; exit 2; }
[[ "$(jq -r '.status' "$second")" == "BLOCKED_DUPLICATE" ]] || { printf '%s\n' 'REQUEST_REGISTRY_BLOCKED: duplicate status missing' >&2; exit 2; }
printf '%s\n' '{"status":"PASS","scenario":"duplicate-request","first":"ACQUIRED","second":"BLOCKED_DUPLICATE","mutationCount":0}'
