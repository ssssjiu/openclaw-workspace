#!/usr/bin/env bash
set -u -o pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
load_payload
validate_packet || exit $?
rollback() { cp "$snapshot" "$target"; }
[[ "$(cat "$target")" == "L3_CANARY" ]] || { printf '%s\n' 'canary state missing; refusing full mutation' >&2; exit 2; }
temp_target="$run_dir/target.next"
trap 'rm -f "$temp_target"' EXIT
printf 'L3_APPLIED\n' > "$temp_target"
mv -f "$temp_target" "$target"
if [[ "$(cat "$target")" != "L3_APPLIED" ]]; then rollback; printf '%s\n' 'full mutation failed; rollback completed' >&2; exit 1; fi
final_sha="$(sha256sum "$target" | awk '{print $1}')"
jq -n --arg runId "$run_id" --arg target "$target" --arg finalSha256 "$final_sha" '{status:"APPLY_PASS",runId:$runId,target:$target,finalSha256:$finalSha256,rollbackAvailable:true,sideEffects:["approved workspace file modified"]}' | tee "$run_dir/apply.json"
