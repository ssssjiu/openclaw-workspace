#!/usr/bin/env bash
set -u -o pipefail
[[ $# -eq 1 ]] || { printf 'usage: %s <run-dir>\n' "$0" >&2; exit 2; }
run_dir="$(realpath "$1")"
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
result="$run_dir/evaluator-result.json"
[[ -f "$run_dir/preflight.json" && -f "$run_dir/identity.json" && -f "$run_dir/canary.json" && -f "$run_dir/create.json" && -f "$run_dir/verification.json" ]] || {
  jq -n '{taskId:"pull-request",status:"BLOCKED_EVALUATION",checks:[],requiredFixes:["pull request evidence incomplete"],summary:"Independent verifier refused incomplete PR evidence."}' > "$result"
  exit 2
}
if jq -e --slurpfile preflight "$run_dir/preflight.json" --slurpfile identity "$run_dir/identity.json" --slurpfile canary "$run_dir/canary.json" --slurpfile create "$run_dir/create.json" --slurpfile verification "$run_dir/verification.json" '
  ($preflight[0].status=="PREFLIGHT_PASS" and
   $identity[0].status=="IDENTITY_PASS" and $identity[0].source=="gateway_verified" and
   $canary[0].status=="CANARY_PASS" and
   $create[0].status=="PR_CREATE_PASS" and $create[0].merge==false and $create[0].deploy==false and
   $verification[0].status=="VERIFY_PASS" and $verification[0].merge==false and $verification[0].deploy==false)
' >/dev/null 2>&1; then
  jq -n '{taskId:"pull-request",status:"PASS",checks:[{criterion:"preflight, identity, canary, create, and post-check evidence agree",result:"pass",evidence:"all PR artifacts independently checked"}],requiredFixes:[],summary:"Independent PR verifier accepted the approval-bound evidence."}' > "$result"
else
  jq -n '{taskId:"pull-request",status:"BLOCKED_EVALUATION",checks:[],requiredFixes:["PR evidence contradictory or incomplete"],summary:"Independent PR verifier rejected the evidence packet."}' > "$result"
  exit 2
fi
sha256sum "$result" > "$run_dir/evaluator-result.sha256"
bash "$root/loops/finalize-state.sh" "$run_dir" "$result" fresh-verifier >/dev/null || exit $?
