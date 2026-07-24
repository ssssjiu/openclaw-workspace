#!/usr/bin/env bash
set -u -o pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
load_payload
validate_packet || exit $?
[[ "$(sha256sum "$target" | awk '{print $1}')" == "$before_sha" ]] || { printf '%s\n' 'target changed after preflight' >&2; exit 2; }
temp_target="$run_dir/target.canary"
trap 'rm -f "$temp_target"' EXIT
printf 'L3_CANARY\n' > "$temp_target"
mv -f "$temp_target" "$target"
canary_sha="$(sha256sum "$target" | awk '{print $1}')"
jq -n --arg runId "$run_id" --arg target "$target" --arg canarySha256 "$canary_sha" '{status:"CANARY_PASS",runId:$runId,target:$target,canarySha256:$canarySha256,sideEffects:["temporary canary mutation of approved workspace file"]}' | tee "$run_dir/canary.json"
