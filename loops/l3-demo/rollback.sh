#!/usr/bin/env bash
set -u -o pipefail
workspace_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
if [[ $# -ne 1 ]]; then printf 'usage: %s <run-id>\n' "$0" >&2; exit 2; fi
run_id="$1"
[[ "$run_id" =~ ^[0-9]{8}T[0-9]{6}Z$ ]] || { printf '%s\n' 'BLOCKED_SCOPE: invalid L3 run id' >&2; exit 2; }
run_root="$workspace_root/loops/l3-demo/runs"
run_dir="$run_root/$run_id"
[[ "$(realpath -m "$run_dir")" == "$run_root/$run_id" ]] || { printf '%s\n' 'BLOCKED_SCOPE: rollback path escapes L3 runs directory' >&2; exit 2; }
target="$workspace_root/loops/l3-demo/target.txt"
snapshot="$run_dir/snapshot-target.txt"
[[ -f "$snapshot" ]] || { printf '%s\n' 'snapshot missing; rollback refused' >&2; exit 2; }
snapshot_real="$(realpath "$snapshot")"
case "$snapshot_real" in
  "$run_dir"/*) ;;
  *) printf '%s\n' 'BLOCKED_SCOPE: snapshot resolves outside L3 run directory' >&2; exit 2 ;;
esac
[[ "$(realpath "$target")" == "$workspace_root/loops/l3-demo/target.txt" ]] || { printf '%s\n' 'BLOCKED_SCOPE: rollback target realpath mismatch' >&2; exit 2; }
snapshot_sha="$(sha256sum "$snapshot" | awk '{print $1}')"
cp "$snapshot" "$target"
restored_sha="$(sha256sum "$target" | awk '{print $1}')"
[[ "$restored_sha" == "$snapshot_sha" ]] || { printf '%s\n' 'rollback verification failed: restored SHA differs from snapshot' >&2; exit 1; }
jq -n --arg runId "$run_id" --arg target "$target" --arg snapshotSha256 "$snapshot_sha" --arg restoredSha256 "$restored_sha" '{status:"ROLLBACK_PASS",runId:$runId,target:$target,snapshotSha256:$snapshotSha256,restoredSha256:$restoredSha256,checks:[{criterion:"restored target equals snapshot",result:"pass",evidence:"snapshot and restored SHA-256 match"}],sideEffects:["approved workspace file restored from snapshot"]}' | tee "$run_dir/rollback.json"
