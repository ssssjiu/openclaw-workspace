#!/usr/bin/env bash
set -u -o pipefail
packet="$(cat)"
run_dir="$(jq -r '.runDir' <<<"$packet")"
target="$(jq -r '.target' <<<"$packet")"
[[ "$(cat "$target")" == LIVE_APPLIED ]] || { printf '%s\n' 'LIVE_APPROVAL_BLOCKED: mutation result mismatch' >&2; exit 2; }
jq -n --arg runDir "$run_dir" '{status:"VERIFY_PASS",runDir:$runDir,mutationCount:1,evidence:["temporary target content equals LIVE_APPLIED"]}' | tee "$run_dir/verification.json"
