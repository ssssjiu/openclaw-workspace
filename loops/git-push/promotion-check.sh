#!/usr/bin/env bash
set -u -o pipefail
[[ $# -eq 2 ]] || { printf 'usage: %s <run-dir> <flow-id>\n' "$0" >&2; exit 2; }
workspace_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"; source "$workspace_root/verification/openclaw-cli.sh"; run_dir="$(realpath "$1")"; flow_id="$2"; failures=(); checks=(); check(){ local id="$1" ok="$2" evidence="$3"; checks+=("$(jq -cn --arg id "$id" --arg result "$([[ "$ok" == true ]] && echo pass || echo fail)" --arg evidence "$evidence" '{checkId:$id,result:$result,evidence:$evidence}')"); [[ "$ok" == true ]] || failures+=("$id"); }
[[ -f "$run_dir/preflight.json" && -f "$run_dir/canary.json" && -f "$run_dir/push.json" && -f "$run_dir/verification.json" && -f "$run_dir/identity.json" && -f "$run_dir/evaluator-result.json" && -f "$run_dir/evaluator-result.sha256" && -f "$run_dir/observability.json" ]] && check artifacts true "all push artifacts exist" || check artifacts false "push evidence incomplete"
[[ -s "$run_dir/evaluator-result.sha256" ]] && (cd "$run_dir" && sha256sum -c evaluator-result.sha256 >/dev/null 2>&1) && check evaluator_integrity true "evaluator hash matches" || check evaluator_integrity false "evaluator hash mismatch"
jq -e '.status=="PASS"' "$run_dir/evaluator-result.json" >/dev/null 2>&1 && check evaluator true "fresh evaluator PASS" || check evaluator false "fresh evaluator not PASS"
jq -e '.status=="VERIFY_PASS" and .remoteCommit == ($commit)' --arg commit "$(jq -r .commit "$run_dir/preflight.json")" "$run_dir/verification.json" >/dev/null 2>&1 && check remote_ref true "remote ref equals approved commit" || check remote_ref false "remote ref mismatch"
bash "$workspace_root/contracts/validate-approval-identity.sh" "$run_dir/identity.json" "$workspace_root/loops/git-push/criteria.json" "$flow_id" >/dev/null 2>&1 && check approval_identity true "gateway identity PASS" || check approval_identity false "identity invalid"
jq -e '.schemaVersion==2 and .finalEvaluatorStatus=="PASS"' "$run_dir/observability.json" >/dev/null 2>&1 && check observability true "observability PASS" || check observability false "observability invalid"
openclaw_cli tasks flow show "$flow_id" --json 2>/dev/null | jq -e '.status=="succeeded"' >/dev/null 2>&1 && check managed_flow true "managed flow succeeded" || check managed_flow false "managed flow failed"
status=PASS; (( ${#failures[@]} )) && status=BLOCKED
jq -n --arg status "$status" --arg flowId "$flow_id" --arg failures "$(IFS=,; echo "${failures[*]}")" --argjson checks "[$(IFS=,; echo "${checks[*]}")]" '{status:$status,flowId:$flowId,checks:$checks,failedChecks:(if $failures=="" then [] else ($failures|split(",")) end)}'
[[ "$status" == PASS ]]
