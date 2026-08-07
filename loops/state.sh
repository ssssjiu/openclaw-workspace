#!/usr/bin/env bash
set -u -o pipefail

usage() { printf 'usage: %s <init|checkpoint> <run-dir> ...\n' "$0" >&2; exit 2; }
[[ $# -ge 2 ]] || usage
workspace_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
command="$1"
run_dir="$(realpath -m "$2")"
state="$run_dir/state.json"
fail() { printf 'LOOP_STATE_BLOCKED: %s\n' "$1" >&2; exit 2; }
[[ "$run_dir" == "$workspace_root/loops/"* ]] || fail 'run directory outside loops root'

atomic_write() {
  local source="$1"; local tmp="${state}.tmp.$$"
  install -m 600 "$source" "$tmp" && mv -f -- "$tmp" "$state" || { rm -f -- "$tmp"; fail 'atomic state write failed'; }
}

case "$command" in
  init)
    [[ $# -ge 7 && $# -le 10 ]] || usage
    run_id="$3"; task_id="$4"; max_seconds="$5"; max_actions="$6"; max_retries="$7"; flow_id="${8:-}"; max_tokens="${9:-100000}"; max_same_error="${10:-2}"
    [[ ! -e "$state" ]] || fail 'state already exists'
    [[ "$run_id" =~ ^[A-Za-z0-9._:/-]{1,180}$ && "$task_id" =~ ^[A-Za-z0-9._:/-]{1,180}$ ]] || fail 'unsafe run or task id'
    [[ "$max_seconds" =~ ^[1-9][0-9]*$ && "$max_actions" =~ ^[1-9][0-9]*$ && "$max_retries" =~ ^[0-9]+$ && "$max_tokens" =~ ^[1-9][0-9]*$ && "$max_same_error" =~ ^[1-9][0-9]*$ ]] || fail 'invalid budget'
    mkdir -p "$run_dir"; chmod 700 "$run_dir"
    now="$(date --iso-8601=seconds)"
    jq -n --arg runId "$run_id" --arg taskId "$task_id" --arg flowId "$flow_id" --arg now "$now" --argjson maxSeconds "$max_seconds" --argjson maxActions "$max_actions" --argjson maxRetries "$max_retries" --argjson maxTokens "$max_tokens" --argjson maxSameError "$max_same_error" '{schemaVersion:1,runId:$runId,taskId:$taskId,flowId:$flowId,status:"QUEUED",currentStep:"queued",attempt:0,maxAttempts:($maxRetries+1),retryCount:0,toolActions:0,tokenUsage:0,sameErrorCount:0,lastErrorFingerprint:"",budgets:{maxTotalSeconds:$maxSeconds,maxToolActions:$maxActions,maxRetries:$maxRetries,maxTokens:$maxTokens,maxSameError:$maxSameError},checkpoint:{id:"initial",statusAt:"QUEUED",createdAt:$now,resumeRequired:false},evidence:[],startedAt:$now,updatedAt:$now}' > "$run_dir/state.init.json"
    atomic_write "$run_dir/state.init.json"; rm -f -- "$run_dir/state.init.json"
    printf 'LOOP_STATE_INIT_PASS runId=%s\n' "$run_id"
    ;;
  checkpoint)
    [[ $# -ge 5 && $# -le 9 ]] || usage
    status="$3"; step="$4"; tool_actions="${5:-}"; retry_count="${6:-}"; token_usage="${7:-}"; error_fingerprint="${8:-}"
    [[ "$status" =~ ^(PREFLIGHT|EXECUTING|VERIFYING|DELIVERING|APPROVED|SUCCEEDED|RETRY|NEEDS_WORK|BLOCKED|BLOCKED_EVALUATION)$ ]] || fail 'invalid lifecycle status'
    [[ -f "$state" ]] || fail 'state missing'
    run_id="$(jq -r '.runId' "$state")"
    [[ -n "$tool_actions" ]] || tool_actions="$(jq -r '.toolActions' "$state")"
    [[ -n "$retry_count" ]] || retry_count="$(jq -r '.retryCount' "$state")"
    [[ -n "$token_usage" ]] || token_usage="$(jq -r '.tokenUsage' "$state")"
    [[ "$tool_actions" =~ ^[0-9]+$ && "$retry_count" =~ ^[0-9]+$ && "$token_usage" =~ ^[0-9]+$ ]] || fail 'invalid checkpoint counters'
    if [[ -n "$error_fingerprint" && "$error_fingerprint" == "$(jq -r '.lastErrorFingerprint' "$state")" ]]; then
      predicted_errors=$(( $(jq -r '.sameErrorCount' "$state") + 1 ))
      (( predicted_errors <= $(jq -r '.budgets.maxSameError' "$state") )) || fail 'repeated error budget exceeded'
    fi
    bash "$workspace_root/verification/validate-loop-state.sh" "$state" >/dev/null || exit $?
    bash "$workspace_root/verification/check-loop-budget.sh" "$state" "$tool_actions" "$(date +%s)" "$token_usage" >/dev/null || exit $?
    now="$(date --iso-8601=seconds)"
    jq --arg status "$status" --arg step "$step" --arg id "${step}-${status}-${RANDOM}" --arg now "$now" --arg fingerprint "$error_fingerprint" --argjson toolActions "$tool_actions" --argjson retryCount "$retry_count" --argjson tokenUsage "$token_usage" 'if ($fingerprint|length)>0 and $fingerprint == .lastErrorFingerprint then .sameErrorCount += 1 elif ($fingerprint|length)>0 then .sameErrorCount=1 else .sameErrorCount=0 end | .lastErrorFingerprint=(if ($fingerprint|length)>0 then $fingerprint else .lastErrorFingerprint end) | .status=$status | .currentStep=$step | .toolActions=$toolActions | .tokenUsage=$tokenUsage | .retryCount=$retryCount | .checkpoint={id:$id,statusAt:$status,createdAt:$now,resumeRequired:($status=="APPROVED")} | .updatedAt=$now' "$state" > "${state}.next"
    atomic_write "${state}.next"; rm -f -- "${state}.next"
    printf 'LOOP_STATE_CHECKPOINT_PASS runId=%s status=%s step=%s\n' "$run_id" "$status" "$step"
    ;;
  *) usage ;;
esac
