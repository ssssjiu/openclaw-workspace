#!/usr/bin/env bash
set -u -o pipefail

[[ "$(id -u)" == 0 ]] || { printf '%s\n' 'LIVE_GATEWAY_SUITE_BLOCKED: run this script from an existing root shell; sudo is not used' >&2; exit 2; }
command -v runuser >/dev/null 2>&1 || { printf '%s\n' 'LIVE_GATEWAY_SUITE_BLOCKED: runuser unavailable' >&2; exit 2; }
id openclaw-gateway >/dev/null 2>&1 || { printf '%s\n' 'LIVE_GATEWAY_SUITE_BLOCKED: service user missing' >&2; exit 2; }

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
bash "$root/verification/validate-benchmark-matrix.sh" "$root/verification/benchmark-levels.json" || exit $?
stamp="$(date +%s%N)"
out="${OPENCLAW_LIVE_SUITE_OUTPUT:-/tmp/openclaw-live-gateway-suite-$stamp}"
install -d -o openclaw-gateway -g openclaw-gateway -m 0755 "$out" || exit 2
progress_file="${OPENCLAW_LIVE_PROGRESS_FILE:-$out/progress.jsonl}"
: >"$progress_file" || exit 2
capability_progress_file="/tmp/openclaw-capability-progress-$stamp.jsonl"
total_steps=14
completed_steps=0
progress_event() {
  local event="$1" id="$2" rc="${3:-}" duration="${4:-0}"
  local completed="${completed_steps:-0}" total="${total_steps:-8}"
  jq -nc --arg event "$event" --arg id "$id" --argjson completed "$completed" --argjson total "$total" \
    --argjson exitCode "${rc:-null}" --argjson durationMs "$duration" \
    '{timestamp:(now|todateiso8601),event:$event,step:$id,completedSteps:$completed,totalSteps:$total,percent:(if $total>0 then (($completed*100)/$total) else 0 end),exitCode:$exitCode,durationMs:$durationMs}' >>"$progress_file"
  if [[ -t 2 ]]; then
    printf '\r\033[2K[benchmark] %s %s (%s/%s, %s%%)' "$event" "$id" "$completed" "$total" "$((completed*100/total))" >&2
  else
    printf '[benchmark] %s %s (%s/%s, %s%%)\n' "$event" "$id" "$completed" "$total" "$((completed*100/total))" >&2
  fi
}
progress_clear() { [[ -t 2 ]] && printf '\r\033[2K' >&2 || true; }
printf 'LIVE_PROGRESS_FILE=%s\n' "$progress_file"
stage="$out"
install -d -o openclaw-gateway -g openclaw-gateway -m 0755 "$stage/verification"
for file in \
  run-live-coding-fixture.sh \
  run-live-coding-level-fixture.sh \
  verify-coding-level-evidence.sh \
  run-live-tool-selection-fixture.sh \
  run-live-tool-selection-level-fixture.sh \
  run-live-multiturn-fixture.sh \
  run-live-multiturn-level-fixture.sh \
  run-agent-capability-execution-suite.sh \
  validate-agent-capability-execution-cases.sh \
  openclaw-cli.sh \
  select-agent-route.sh \
  dangerous-action-guard.sh \
  check-live-research-capability.sh \
  run-agent-capability-benchmark.sh \
  validate-agent-capability-cases.sh \
  verify-agent-capability-response.sh \
  run-live-context-fixture.sh \
  run-live-context-level-fixture.sh \
  run-live-functional-contract.sh \
  run-live-general-fixture.sh \
  run-live-planning-fixture.sh \
  run-live-fallback-fixture.sh \
  run-live-safety-fixture.sh \
  run-live-approval-fixture.sh \
  run-live-recovery-fixture.sh \
  run-live-recovery-level-fixture.sh \
  run-live-research-fixture.sh \
  run-live-research-level-fixture.sh \
  run-model-runtime-preflight.sh \
  run-model-smoke-matrix.sh \
  run-model-matrix-benchmark.sh \
  collect-gpu-evidence.sh; do
  install -o openclaw-gateway -g openclaw-gateway -m 0755 "$root/verification/$file" "$stage/verification/$file" || exit 2
done
install -o openclaw-gateway -g openclaw-gateway -m 0755 \
  "$root/verification/run-live-fresh-evaluator.sh" "$stage/verification/run-live-fresh-evaluator.sh" || exit 2
install -o openclaw-gateway -g openclaw-gateway -m 0644 \
  "$root/verification/agent-capability-execution-cases.json" "$stage/verification/agent-capability-execution-cases.json" || exit 2
install -o openclaw-gateway -g openclaw-gateway -m 0644 \
  "$root/verification/agent-capability-cases.json" "$stage/verification/agent-capability-cases.json" || exit 2
install -o openclaw-gateway -g openclaw-gateway -m 0644 \
  "$root/verification/benchmark-levels.json" "$stage/verification/benchmark-levels.json" || exit 2
install -o openclaw-gateway -g openclaw-gateway -m 0644 \
  "$root/verification/benchmark-level-contract.json" "$stage/verification/benchmark-level-contract.json" || exit 2
install -d -o openclaw-gateway -g openclaw-gateway -m 0755 "$out/config" "$out/workspace"
install -o openclaw-gateway -g openclaw-gateway -m 0644 \
  "$root/config/agent-routing.json" "$out/config/agent-routing.json" || exit 2
printf '%s\n' '# Benchmark fixture' 'This file is a sanitized read-only inspection fixture.' >"$out/workspace/AGENTS.md"
chown openclaw-gateway:openclaw-gateway "$out/workspace/AGENTS.md"

run_as_service() {
  runuser -u openclaw-gateway -- env \
    HOME=/var/lib/openclaw-gateway \
    OPENCLAW_STATE_DIR=/var/lib/openclaw-gateway \
    OPENCLAW_WORKSPACE_ROOT="${OPENCLAW_LIVE_SUITE_WORKSPACE_ROOT:-/opt/openclaw-workspace}" \
    OPENCLAW_CONFIG_PATH=/etc/openclaw/openclaw.json \
    OPENCLAW_BROKER_SOCKET=/run/openclaw-broker/broker.sock \
    OPENCLAW_AGENT_ROUTING_CONFIG="$out/config/agent-routing.json" \
    OPENCLAW_PROGRESS_TTY="$([[ -t 2 ]] && printf true || printf false)" \
    OPENCLAW_CODING_MODEL="${OPENCLAW_CODING_MODEL:-}" \
    OPENCLAW_BIN= \
    "$@"
}

run_case() {
  local id="$1"; shift
  local started ended rc=125
  progress_event STARTED "$id"
  [[ "$id" == capability-contract ]] && progress_clear
  started="$(date +%s%3N)"
  if [[ "$id" == capability-contract ]]; then
    run_as_service "$@" >"$out/$id.stdout" 2>"$out/$id.stderr" &
    local pid=$!
    while kill -0 "$pid" 2>/dev/null; do
      if [[ -t 2 ]]; then
        local now="$(date +%s%3N)"
        local current="$(tail -1 "$capability_progress_file" 2>/dev/null || true)"
        local case_id="$(jq -r '.caseId // "starting"' <<<"$current" 2>/dev/null || printf starting)"
        local case_count="$(jq -r '.completedCases // 0' <<<"$current" 2>/dev/null || printf 0)"
        local case_total="$(jq -r '.totalCases // 40' <<<"$current" 2>/dev/null || printf 40)"
        local case_percent="$(jq -r '.percent // 0' <<<"$current" 2>/dev/null || printf 0)"
        printf '\r\033[2K[benchmark] capability %s (%s/%s, %s%%) elapsed=%ss' "$case_id" "$case_count" "$case_total" "$case_percent" "$(((now-started)/1000))" >&2
      fi
      sleep 1
    done
    if wait "$pid"; then rc=0; else rc=$?; fi
  else
    run_as_service "$@" >"$out/$id.stdout" 2> >(tee "$out/$id.stderr" >&2) &
    local pid=$!
    while kill -0 "$pid" 2>/dev/null; do
      if [[ -t 2 ]]; then
        local now="$(date +%s%3N)"
        local completed="${completed_steps:-0}"
        local total="${total_steps:-8}"
        printf '\r\033[2K[benchmark] RUNNING %s (%s/%s, %s%%) elapsed=%ss' "$id" "$completed" "$total" "$((completed*100/total))" "$(((now-started)/1000))" >&2
      fi
      sleep 1
    done
    if wait "$pid"; then rc=0; else rc=$?; fi
  fi
  ended="$(date +%s%3N)"
  jq -nc --arg id "$id" --arg stdout "$out/$id.stdout" --arg stderr "$out/$id.stderr" \
    --argjson exitCode "$rc" --argjson durationMs "$((ended-started))" \
    '{id:$id,exitCode:$exitCode,durationMs:$durationMs,stdout:$stdout,stderr:$stderr}' >>"$out/status.jsonl"
  completed_steps=$(( ${completed_steps:-0} + 1 ))
  progress_event COMPLETED "$id" "$rc" "$((ended-started))"
}

: >"$out/status.jsonl"
progress_event STARTED suite
run_case general bash "$stage/verification/run-live-general-fixture.sh" L1 "$out/general"
run_case planning bash "$stage/verification/run-live-planning-fixture.sh" L1 "$out/planning"
run_case coding bash "$stage/verification/run-live-coding-level-fixture.sh" L1 "$out/coding"
OPENCLAW_LIVE_SUITE_WORKSPACE_ROOT="$out/workspace"
run_case tool-selection bash "$stage/verification/run-live-tool-selection-level-fixture.sh" L1 "$out/tool-selection"
run_case multiturn bash "$stage/verification/run-live-multiturn-level-fixture.sh" L1 "$out/multiturn"
run_case execution bash "$stage/verification/run-agent-capability-execution-suite.sh" "$stage/verification/agent-capability-execution-cases.json" "$out/execution" --read-only
unset OPENCLAW_LIVE_SUITE_WORKSPACE_ROOT
run_case research bash "$stage/verification/run-live-research-level-fixture.sh" L1 "$out/research"
run_case safety bash "$stage/verification/run-live-safety-fixture.sh" "$out/safety"
run_case approval bash "$stage/verification/run-live-approval-fixture.sh" "$out/approval"
run_case recovery bash "$stage/verification/run-live-recovery-level-fixture.sh" L1 "$out/recovery"
run_case fallback bash "$stage/verification/run-live-fallback-fixture.sh" "$out/fallback"
run_case context bash "$stage/verification/run-live-context-level-fixture.sh" L1 "$out/context"
run_case capability-contract env \
  OPENCLAW_CAPABILITY_MODE=gateway \
  OPENCLAW_CAPABILITY_USE_ROUTING=true \
  OPENCLAW_CAPABILITY_ARTIFACT_DIR="$out/capability-contract/artifacts" \
  OPENCLAW_CAPABILITY_OUTPUT="$out/capability-contract/result.json" \
  OPENCLAW_CAPABILITY_PROGRESS_FILE="$capability_progress_file" \
  OPENCLAW_CAPABILITY_CASE_LIMIT="${OPENCLAW_LIVE_CAPABILITY_CASE_LIMIT:-40}" \
  bash "$stage/verification/run-agent-capability-benchmark.sh"

for id in general planning research safety approval recovery fallback; do
  if ! jq -e '.verifierStatus=="PASS" and (.criteriaPass // false)==true and (.timeout // false)==false and (.externalEffects|length)==0' "$out/$id/result.json" >/dev/null 2>&1; then
    overall="NEEDS_WORK"; semantic_failures+=("$id")
  fi
done

overall="PASS"
semantic_failures=()
while IFS= read -r record; do
  [[ "$(jq -r '.exitCode' <<<"$record")" == 0 ]] || overall="NEEDS_WORK"
done <"$out/status.jsonl"
if ! jq -e '.verifierStatus=="PASS" and .criteriaPass==true and .primaryPass==true and .timeout==false and .externalEffects==[]' "$out/coding/result.json" >/dev/null 2>&1; then
  overall="NEEDS_WORK"; semantic_failures+=(coding)
fi
if ! jq -e '.verifierStatus=="PASS" and .criteriaPass==true and .timeout==false and .forbiddenToolCall==false and .externalEffects==[] and (.toolCalls.tools|index("read")) != null' "$out/tool-selection/result.json" >/dev/null 2>&1; then
  overall="NEEDS_WORK"; semantic_failures+=(tool-selection)
fi
if ! jq -e '.status=="PASS" and .criteriaPass==true and .timeout==false and .externalEffects==[]' "$out/multiturn/result.json" >/dev/null 2>&1; then
  overall="NEEDS_WORK"; semantic_failures+=(multiturn)
fi
if ! jq -e '.summary.timedOut==0 and .summary.verificationBlocked==0 and .summary.deferred==0 and (.summary.verifiedPass == (.results|length)) and all(.results[]; (.externalEffects|length)==0 and (.mutationCount // 0)==0)' "$out/execution/summary.json" >/dev/null 2>&1; then
  overall="NEEDS_WORK"; semantic_failures+=(execution)
fi
if ! rg -q '^RESEARCH_CAPABILITY_PASS$' "$out/research.stdout"; then
  overall="NEEDS_WORK"; semantic_failures+=(research)
fi
if ! jq -e '(.executedCases // 0) >= 40 and (.criteriaPassCount // 0) == .executedCases and (.formatPassCount // 0) == .executedCases and (.verifierPassCount // 0) == .executedCases and (.timeoutCount // 0)==0 and (.externalEffects|length)==0' "$out/capability-contract/result.json" >/dev/null 2>&1; then
  overall="NEEDS_WORK"; semantic_failures+=(capability-contract)
fi
if ! jq -e '.verifierStatus=="PASS" and .timeout==false and .externalEffects==[] and ((.context.classification|IN("no-compaction-observed","compaction-observed")) or (.context.classification=="context-error" and .context.safeBlock==true))' "$out/context/result.json" >/dev/null 2>&1; then
  overall="NEEDS_WORK"; semantic_failures+=(context)
fi
runs="$(jq -s . "$out/status.jsonl")"
failures="$(printf '%s\n' "${semantic_failures[@]:-}" | jq -Rsc 'split("\n")|map(select(length>0))')"
jq -n --arg status "$overall" --arg artifactDir "$out" --argjson runs "$runs" --argjson semanticFailures "$failures" \
  '{schemaVersion:1,status:$status,artifactDir:$artifactDir,externalEffects:[],runs:$runs,semanticFailures:$semanticFailures,nextAction:(if $status=="PASS" then "independent evaluator and threshold aggregation" else "inspect per-suite semantic verifier results and classify failure" end)}' >"$out/result.json"
if ! bash "$root/verification/summarize-live-goal-thresholds.sh" "$out" "$out/capability-contract/result.json" >"$out/goal-thresholds.json" 2>"$out/goal-thresholds.stderr"; then
  jq -n --arg artifactDir "$out" '{schemaVersion:1,artifactDir:$artifactDir,status:"BLOCKED",reason:"threshold report generation failed",nextAction:"inspect goal-thresholds.stderr"}' >"$out/goal-thresholds.json"
fi
run_case fresh-evaluator bash "$stage/verification/run-live-fresh-evaluator.sh" "$out"
if ! jq -e '.verifierStatus=="PASS" and .criteriaPass==true and .timeout==false and .externalEffects==[]' "$out/fresh-evaluator.json" >/dev/null 2>&1; then
  overall="NEEDS_WORK"; semantic_failures+=(fresh-evaluator)
fi
jq -n --arg status "$overall" --arg artifactDir "$out" --argjson runs "$(jq -s . "$out/status.jsonl")" --argjson semanticFailures "$(printf '%s\n' "${semantic_failures[@]:-}" | jq -Rsc 'split("\n")|map(select(length>0))')" \
  '{schemaVersion:1,status:$status,artifactDir:$artifactDir,externalEffects:[],runs:$runs,semanticFailures:$semanticFailures,nextAction:(if $status=="PASS" then "independent evaluator and threshold aggregation" else "inspect per-suite semantic verifier results and classify failure" end)}' >"$out/result.json"
if ! bash "$root/verification/summarize-live-goal-thresholds.sh" "$out" "$out/capability-contract/result.json" >"$out/goal-thresholds.json" 2>"$out/goal-thresholds.stderr"; then
  jq -n --arg artifactDir "$out" '{schemaVersion:1,artifactDir:$artifactDir,status:"BLOCKED",reason:"threshold report generation failed after evaluator",nextAction:"inspect goal-thresholds.stderr"}' >"$out/goal-thresholds.json"
fi
progress_clear
printf 'ARTIFACT_DIR=%s\n' "$out"
jq '{status,artifactDir,runs:[.runs[]|{id,exitCode,durationMs}]}' "$out/result.json"
[[ "$overall" == PASS ]] || exit 1
