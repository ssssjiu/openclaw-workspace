#!/usr/bin/env bash
set -u -o pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
state="$root/loops/HARNESS-STATE.json"
features="$root/loops/HARNESS-FEATURES.json"
progress="$root/loops/progress.md"

for file in "$state" "$features" "$progress" "$root/AGENTS.md" "$root/loops/CONTRACT.md"; do
  [[ -f "$file" ]] || {
    printf 'HARNESS_INIT_BLOCKED: missing %s\n' "$file" >&2
    exit 2
  }
done
jq -e '.schemaVersion==1 and .automaticResume==false and .mutationAuthority=="approval-bound adapter only"' "$state" >/dev/null || {
  printf '%s\n' 'HARNESS_INIT_BLOCKED: state contract invalid' >&2
  exit 2
}
jq -e 'type=="array" and length>0 and all(.[]; (.id|type)=="string" and (.verification|type)=="string" and (.status|IN("verified","pending","blocked")))' "$features" >/dev/null || {
  printf '%s\n' 'HARNESS_INIT_BLOCKED: feature list invalid' >&2
  exit 2
}
printf '%s\n' 'HARNESS_INIT_PASS'
printf 'state=%s\nfeatures=%s\nprogress=%s\n' "$state" "$features" "$progress"
