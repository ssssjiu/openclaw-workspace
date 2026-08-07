#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"; matrix_root="$root/verification/benchmark-matrix"
plan=""; output=""; evaluator_model=""; fallback_model=""; fallback_fingerprint=""; execute=false; authority_evidence=""
usage(){ printf '%s\n' 'usage: run-matrix-plan.sh --plan FILE --output DIR [--evaluator-model MODEL] [--fallback-model MODEL --fallback-fingerprint FILE] [--authority-evidence FILE] [--execute]' >&2; }
while (($#)); do case "$1" in --plan) plan="${2:-}"; shift 2;; --output) output="${2:-}"; shift 2;; --evaluator-model) evaluator_model="${2:-}"; shift 2;; --fallback-model) fallback_model="${2:-}"; shift 2;; --fallback-fingerprint) fallback_fingerprint="${2:-}"; shift 2;; --authority-evidence) authority_evidence="${2:-}"; shift 2;; --execute) execute=true; shift;; -h|--help) usage; exit 0;; *) usage; exit 2;; esac; done
[[ -r "$plan" && -n "$output" ]] || { usage; exit 2; }
jq -e '.mode=="benchmark-matrix-plan" and .transport=="gateway" and .liveExecuted==false and (.rows|length)==.rowCount' "$plan" >/dev/null 2>&1 || { printf '%s\n' 'MATRIX_PLAN_BLOCKED: invalid plan' >&2; exit 2; }
count="$(jq -r '.rowCount' "$plan")"
if [[ "$execute" != true ]]; then jq -n --arg plan "$plan" --arg output "$output" --argjson rows "$count" '{schemaVersion:1,mode:"matrix-plan-dry-run",plan:$plan,output:$output,rowCount:$rows,execute:false,externalEffects:[]}'; exit 0; fi
[[ -n "$evaluator_model" ]] || { printf '%s\n' 'MATRIX_PLAN_BLOCKED: --evaluator-model required for execution' >&2; exit 2; }
if [[ -n "$fallback_model" ]]; then
  [[ -r "$fallback_fingerprint" ]] || { printf '%s\n' 'MATRIX_PLAN_BLOCKED: --fallback-fingerprint required with fallback model' >&2; exit 2; }
fi
jq -e 'all(.rows[]; .fingerprintStatus=="COMPLETE" and (.fingerprintPath|type)=="string")' "$plan" >/dev/null 2>&1 || { printf '%s\n' 'MATRIX_PLAN_BLOCKED: every live row requires a complete fingerprint' >&2; exit 2; }
output_abs="$(realpath -m -- "$output")"
if [[ -d "$output_abs" && -n "$(find "$output_abs" -mindepth 1 -maxdepth 1 -print -quit 2>/dev/null)" ]]; then printf '%s\n' 'MATRIX_PLAN_BLOCKED: output must be empty' >&2; exit 2; fi
mkdir -p "$output_abs" || exit 2; : >"$output_abs/progress.jsonl"; : >"$output_abs/results.jsonl"
completed=0; passed=0; failed=0; last_evidence=""
while IFS= read -r row; do
  case_id="$(jq -r '.caseId' <<<"$row")"; variant="$(jq -r '.variantId' <<<"$row")"; model="$(jq -r '.model.name' <<<"$row")"; fingerprint="$(jq -r '.fingerprintPath' <<<"$row")"; row_id="$(jq -r '.rowId' <<<"$row")"; row_out="$output_abs/$row_id"
  jq -nc --arg event STARTED --arg rowId "$row_id" --arg caseId "$case_id" --argjson completed "$completed" --argjson total "$count" '{timestamp:(now|todateiso8601),event:$event,rowId:$rowId,caseId:$caseId,completed:$completed,total:$total,percent:(if $total>0 then ($completed*100/$total) else 0 end)}' >>"$output_abs/progress.jsonl"
  args=(--case "$case_id" --variant "$variant" --model "$model" --fingerprint "$fingerprint" --output "$row_out" --execute)
  [[ -n "$fallback_model" ]] && args+=(--fallback-model "$fallback_model" --fallback-fingerprint "$fallback_fingerprint")
  [[ -n "$authority_evidence" ]] && args+=(--authority-evidence "$authority_evidence")
  if [[ "$case_id" == EVAL-* ]]; then
    if [[ -n "$last_evidence" ]]; then args+=(--input-evidence "$last_evidence"); else failed=$((failed+1)); completed=$((completed+1)); continue; fi
  fi
  if bash "$matrix_root/run-matrix-case.sh" "${args[@]}" >"$row_out.stdout" 2>"$row_out.stderr"; then
    last_evidence="$row_out/result.json"; evaluated="$row_out/evaluated.json"
    if bash "$matrix_root/run-fresh-case-evaluator.sh" --evidence "$last_evidence" --model "$evaluator_model" --output "$evaluated" --execute >"$row_out.evaluator.stdout" 2>"$row_out.evaluator.stderr" && PYTHONDONTWRITEBYTECODE=1 python3 "$matrix_root/check-promotion.py" "$evaluated" >/dev/null; then status=PASS; passed=$((passed+1)); last_evidence="$evaluated"; else status=NEEDS_WORK; failed=$((failed+1)); fi
  else status=NEEDS_WORK; failed=$((failed+1)); fi
  completed=$((completed+1)); jq -nc --arg rowId "$row_id" --arg caseId "$case_id" --arg status "$status" '{rowId:$rowId,caseId:$caseId,status:$status}' >>"$output_abs/results.jsonl"
done < <(jq -c '.rows[]' "$plan")
overall=PASS; ((failed==0 && completed==count)) || overall=NEEDS_WORK
jq -n --arg status "$overall" --argjson rows "$count" --argjson completed "$completed" --argjson passed "$passed" --argjson failed "$failed" '{schemaVersion:1,mode:"matrix-execution-summary",status:$status,rowCount:$rows,completed:$completed,passed:$passed,failed:$failed,externalEffects:[]}' >"$output_abs/summary.json"
cat "$output_abs/summary.json"; [[ "$overall" == PASS ]] || exit 2
