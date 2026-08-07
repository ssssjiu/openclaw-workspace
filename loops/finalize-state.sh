#!/usr/bin/env bash
set -u -o pipefail
[[ $# -eq 3 ]] || { printf 'usage: %s <run-dir> <result-json> <step>\n' "$0" >&2; exit 2; }
run_dir="$(realpath "$1")"; result="$(realpath "$2")"; step="$3"
[[ -f "$run_dir/state.json" && -f "$result" ]] || { printf 'LOOP_FINALIZE_BLOCKED: state or evaluator result missing\n' >&2; exit 2; }
status="$(jq -r '.status // "BLOCKED_EVALUATION"' "$result" 2>/dev/null || printf '%s' BLOCKED_EVALUATION)"
case "$status" in
  PASS|VERIFIED) state_status=SUCCEEDED ;;
  NEEDS_WORK) state_status=NEEDS_WORK ;;
  BLOCKED_EVALUATION|UNKNOWN|*) state_status=BLOCKED_EVALUATION ;;
esac
verifier_status="$( [[ "$state_status" == SUCCEEDED ]] && printf PASS || printf '%s' "$status" )"
jq --arg verifierStatus "$verifier_status" '.verifier={status:$verifierStatus}' "$run_dir/state.json" > "$run_dir/state.final.tmp" || { printf 'LOOP_FINALIZE_BLOCKED: cannot bind verifier result\n' >&2; exit 2; }
install -m 600 "$run_dir/state.final.tmp" "$run_dir/state.json" && rm -f -- "$run_dir/state.final.tmp" || { printf 'LOOP_FINALIZE_BLOCKED: cannot persist verifier binding\n' >&2; exit 2; }
bash "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/state.sh" checkpoint "$run_dir" "$state_status" "$step" 4 0
