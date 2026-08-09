#!/usr/bin/env bash
set -u -o pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
load_payload
validate_packet || exit $?
[[ -f "$run_dir/apply.json" ]] || { printf '%s\n' 'verification inputs missing' >&2; exit 2; }
printf '%s\n' "$(cat "$target")" > "$run_dir/target-content.txt"
if [[ "${M3_FORCE_VERIFY_FAILURE:-0}" == "1" ]]; then
  cp "$snapshot" "$target"
  printf '%s\n' 'M3 forced verification failure; snapshot rollback completed' >&2
  jq -n --arg runId "$run_id" --arg target "$target" --arg snapshotSha256 "$(sha256sum "$snapshot" | awk '{print $1}')" --arg restoredSha256 "$(sha256sum "$target" | awk '{print $1}')" '{status:"NEEDS_WORK",runId:$runId,target:$target,checks:[{criterion:"forced verification failure",result:"fail",evidence:"M3_FORCE_VERIFY_FAILURE=1"},{criterion:"snapshot rollback",result:"pass",evidence:("snapshot SHA " + $snapshotSha256 + " equals restored SHA " + $restoredSha256)}],requiredFixes:["remove forced failure and rerun verification"],summary:"Forced verification failure triggered automatic snapshot rollback."}' | tee "$run_dir/verification.json"
  exit 1
elif [[ "$(cat "$target")" == "M3_APPLIED" ]] && jq -e '.status == "APPLY_PASS" and .target == $target' --arg target "$target" "$run_dir/apply.json" >/dev/null && jq -e '.expectedFinalContent == "M3_APPLIED\n" and .target == "loops/m3-demo/target.txt"' "$criteria_file" >/dev/null; then
  jq -n --arg runId "$run_id" --arg target "$target" '{status:"PASS",runId:$runId,target:$target,checks:[{criterion:"approved target has expected final content",result:"pass",evidence:"target-content.txt is M3_APPLIED"},{criterion:"apply artifact is bound to target",result:"pass",evidence:"apply.json target and status validated"}],requiredFixes:[],summary:"Controlled M3 mutation and post-change verification passed."}' | tee "$run_dir/verification.json"
else
  cp "$snapshot" "$target"
  printf '%s\n' 'M3 verification failed; snapshot rollback completed' >&2
  jq -n --arg runId "$run_id" --arg target "$target" '{status:"NEEDS_WORK",runId:$runId,target:$target,checks:[{criterion:"approved target has expected final content",result:"fail",evidence:"verification mismatch; target restored from snapshot"}],requiredFixes:["inspect verification evidence"],summary:"Post-change verification failed and rollback completed."}' | tee "$run_dir/verification.json"
  exit 1
fi
