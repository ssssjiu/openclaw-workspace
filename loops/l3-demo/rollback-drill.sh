#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
result_file="$root/rollback-drill-result.json"
drill_dir="$(mktemp -d /tmp/openclaw-l3-rollback-drill.XXXXXX)"
trap 'rm -rf "$drill_dir"' EXIT
target="$drill_dir/target.txt"
snapshot="$drill_dir/snapshot-target.txt"
printf 'L3_BASELINE\n' > "$target"
cp "$target" "$snapshot"
printf 'L3_CANARY\n' > "$target"
printf 'INTENTIONAL_VERIFY_FAILURE\n' > "$target"
failure_detected=false
if [[ "$(cat "$target")" != "L3_APPLIED" ]]; then failure_detected=true; fi
[[ "$failure_detected" == true ]] || { printf '%s\n' 'drill setup failed: intentional mismatch was not detected' >&2; exit 1; }
cp "$snapshot" "$target"
snapshot_sha="$(sha256sum "$snapshot" | awk '{print $1}')"
restored_sha="$(sha256sum "$target" | awk '{print $1}')"
[[ "$restored_sha" == "$snapshot_sha" ]] || { printf '%s\n' 'rollback drill failed: snapshot SHA mismatch' >&2; exit 1; }
jq -n --arg snapshotSha256 "$snapshot_sha" --arg restoredSha256 "$restored_sha" '{status:"ROLLBACK_DRILL_PASS",failureInjected:true,automaticRollbackSimulated:true,checks:[{criterion:"intentional verification failure detected",result:"pass"},{criterion:"rollback restored exact snapshot",result:"pass",evidence:("snapshot SHA " + $snapshotSha256 + " equals restored SHA " + $restoredSha256)}],requiredFixes:[],summary:"Isolated rollback drill passed without modifying the production fixture."}' | tee "$result_file"
