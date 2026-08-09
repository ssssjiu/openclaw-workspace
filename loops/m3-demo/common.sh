#!/usr/bin/env bash
set -u -o pipefail

workspace_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
expected_target="$workspace_root/loops/m3-demo/target.txt"
criteria_file="$workspace_root/loops/m3-demo/criteria.json"
workflow_file="$workspace_root/loops/m3-demo/m3-demo.lobster"

load_payload() {
  payload="$(cat)"
  target="$(printf '%s' "$payload" | jq -r '.target // empty')"
  snapshot="$(printf '%s' "$payload" | jq -r '.snapshot // empty')"
  run_id="$(printf '%s' "$payload" | jq -r '.runId // empty')"
  before_sha="$(printf '%s' "$payload" | jq -r '.beforeSha256 // empty')"
  criteria_sha="$(printf '%s' "$payload" | jq -r '.criteriaSha256 // empty')"
  workflow_sha="$(printf '%s' "$payload" | jq -r '.workflowSha256 // empty')"
  preflight_sha="$(printf '%s' "$payload" | jq -r '.preflightSha256 // empty')"
  implementation_hash="$(printf '%s' "$payload" | jq -r '.implementationManifestSha256 // empty')"
  started_epoch="$(printf '%s' "$payload" | jq -r '.startedEpoch // empty')"
  max_total_seconds="$(printf '%s' "$payload" | jq -r '.maxTotalSeconds // empty')"
  run_dir="$workspace_root/loops/m3-demo/runs/$run_id"
}

validate_packet() {
  [[ "$target" == "$expected_target" ]] || { printf '%s\n' 'packet target is outside approved target' >&2; return 2; }
  [[ "$snapshot" == "$run_dir/snapshot-target.txt" && -f "$snapshot" ]] || { printf '%s\n' 'packet snapshot mismatch' >&2; return 2; }
  [[ "$run_id" =~ ^[0-9]{8}T[0-9]{6}Z$ && -d "$run_dir" ]] || { printf '%s\n' 'invalid run id or run directory' >&2; return 2; }
  [[ "$(realpath "$target")" == "$expected_target" ]] || { printf '%s\n' 'target realpath mismatch' >&2; return 2; }
  [[ "$(sha256sum "$criteria_file" | awk '{print $1}')" == "$criteria_sha" ]] || { printf '%s\n' 'criteria hash changed' >&2; return 2; }
  [[ "$(sha256sum "$workflow_file" | awk '{print $1}')" == "$workflow_sha" ]] || { printf '%s\n' 'workflow hash changed' >&2; return 2; }
  [[ "$(sha256sum "$workspace_root/loops/m3-demo/preflight.sh" | awk '{print $1}')" == "$preflight_sha" ]] || { printf '%s\n' 'preflight hash changed' >&2; return 2; }
  [[ -n "$implementation_hash" && "$(bash "$workspace_root/loops/m3-demo/implementation-hash.sh")" == "$implementation_hash" ]] || { printf '%s\n' 'implementation manifest hash changed' >&2; return 2; }
  [[ "$started_epoch" =~ ^[0-9]+$ && "$max_total_seconds" =~ ^[0-9]+$ ]] || { printf '%s\n' 'budget missing from packet' >&2; return 2; }
  (( $(date +%s) - started_epoch <= max_total_seconds )) || { printf '%s\n' 'M3 total budget exceeded' >&2; return 2; }
}
