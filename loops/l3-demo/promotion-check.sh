#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 1 ]]; then printf 'usage: %s <run-directory>\n' "$0" >&2; exit 2; fi
run_dir="$1"
root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
current_implementation_hash="$(bash "$root/implementation-hash.sh" 2>/dev/null || true)"
flow_id="$(jq -r '.flowId // empty' "$run_dir/observability.json" 2>/dev/null || true)"
checks=()
failures=()
check() {
  local id="$1" ok="$2" evidence="$3"
  checks+=("$(jq -cn --arg id "$id" --arg result "$([[ "$ok" == true ]] && echo pass || echo fail)" --arg evidence "$evidence" '{checkId:$id,result:$result,evidence:$evidence}')")
  [[ "$ok" == true ]] || failures+=("$id")
}
[[ -f "$run_dir/preflight.json" && -f "$run_dir/canary.json" && -f "$run_dir/apply.json" && -f "$run_dir/verification.json" && -f "$run_dir/evaluator-result.json" && -f "$run_dir/evaluator-result.sha256" ]] && check l3_artifacts true "all required artifacts exist" || check l3_artifacts false "required L3 artifact missing"
[[ -s "$run_dir/evaluator-result.sha256" ]] && (cd "$run_dir" && sha256sum -c evaluator-result.sha256 >/dev/null 2>&1) && check evaluator_integrity true "evaluator result hash matches" || check evaluator_integrity false "evaluator result hash mismatch"
jq -e '.status == "PASS"' "$run_dir/evaluator-result.json" >/dev/null 2>&1 && check fresh_evaluator true "evaluator-result.json status PASS" || check fresh_evaluator false "fresh evaluator is not PASS"
jq -e '.status == "ROLLBACK_DRILL_PASS"' "$root/rollback-drill-result.json" >/dev/null 2>&1 && check rollback_drill true "rollback-drill-result.json status PASS" || check rollback_drill false "rollback drill result missing or failed"
jq -e --arg implementationHash "$current_implementation_hash" '.schemaVersion == 2 and .implementationManifestSha256 == $implementationHash' "$run_dir/observability.json" >/dev/null 2>&1 && bash "$root/../../verification/validate-observability.sh" "$run_dir/observability.json" >/dev/null 2>&1 && check observability true "observability v2 and implementation binding valid" || check observability false "observability or implementation binding invalid"
if [[ -n "$flow_id" ]] && command -v openclaw >/dev/null 2>&1; then
  flow_status="$(openclaw tasks flow show "$flow_id" --json 2>/dev/null | jq -r '.status // empty' 2>/dev/null || true)"
  [[ "$flow_status" == succeeded ]] && check managed_flow true "flow $flow_id succeeded" || check managed_flow false "flow $flow_id status=${flow_status:-unavailable}"
else
  check managed_flow false "flowId missing from observability or openclaw CLI unavailable"
fi
if [[ -f "$run_dir/identity.json" ]] && "$root/../../contracts/validate-approval-identity.sh" "$run_dir/identity.json" "$root/criteria.json" "$flow_id" >/dev/null 2>&1; then
  check approval_identity true "gateway-verified identity evidence contract PASS"
else
  check approval_identity false "missing or invalid gateway-verified approval identity evidence"
fi
scope_material="$(jq -cS 'if (.taskId|type)=="string" and (.target|type)=="string" and (.criteriaSha256|type)=="string" and (.workflowSha256|type)=="string" and (.preflightSha256|type)=="string" and (.implementationManifestSha256|type)=="string" and (.expectedBaseline|type)=="string" and (.plannedChange|type)=="string" then {taskId,target,criteriaSha256,workflowSha256,preflightSha256,implementationManifestSha256,expectedBaseline,plannedChange} else empty end' "$run_dir/preflight.json" 2>/dev/null || true)"
scope_sha="$(printf '%s' "$scope_material" | sha256sum | awk '{print $1}')"
jq -e --arg scopeSha256 "$scope_sha" '.source=="gateway_verified" and (.assertionPayload|fromjson|.scopeSha256==$scopeSha256)' "$run_dir/identity.json" >/dev/null 2>&1 && check approval_scope_binding true "approval identity bound to L3 execution scope" || check approval_scope_binding false "approval identity scope binding invalid"
if command -v openclaw >/dev/null 2>&1; then
  audit_critical="$(openclaw security audit --json 2>/dev/null | jq -r '.summary.critical // empty' 2>/dev/null || true)"
  [[ "$audit_critical" == "0" ]] && check audit_critical true "security audit critical=0" || check audit_critical false "security audit critical=${audit_critical:-unavailable}"
else
  check audit_critical false "openclaw CLI unavailable for security audit"
fi
status=PASS
(( ${#failures[@]} == 0 )) || status=BLOCKED
jq -n --arg status "$status" --arg runId "$(basename "$run_dir")" --arg flowId "$flow_id" --arg failures "$(IFS=,; echo "${failures[*]}")" --argjson checks "[$(IFS=,; echo "${checks[*]}")]" '{status:$status,runId:$runId,flowId:$flowId,checks:$checks,failedChecks:(if $failures=="" then [] else ($failures|split(",")) end),summary:(if $status=="PASS" then "Production promotion criteria passed." else "Production promotion blocked until failed criteria are resolved." end)}' | tee "$run_dir/promotion-result.json"
[[ "$status" == PASS ]] && exit 0 || exit 2
