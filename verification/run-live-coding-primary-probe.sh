#!/usr/bin/env bash
set -u -o pipefail

[[ "$(id -u)" == 0 ]] || { printf '%s\n' 'CODING_PRIMARY_PROBE_BLOCKED: run from an existing root shell; sudo is not used' >&2; exit 2; }
command -v runuser >/dev/null 2>&1 || { printf '%s\n' 'CODING_PRIMARY_PROBE_BLOCKED: runuser unavailable' >&2; exit 2; }
id openclaw-gateway >/dev/null 2>&1 || { printf '%s\n' 'CODING_PRIMARY_PROBE_BLOCKED: service user missing' >&2; exit 2; }

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
attempts="${OPENCLAW_CODING_PRIMARY_ATTEMPTS:-3}"
stamp="$(date +%s%N)"
out="${OPENCLAW_CODING_PRIMARY_OUTPUT:-/tmp/openclaw-coding-primary-probe-$stamp}"
runtime="${OPENCLAW_RUNTIME_ENTRYPOINT:-/opt/openclaw-runtime/openclaw/dist/index.js}"
primary_model='ollama/qwen3-coder:30b'
[[ "$attempts" =~ ^[1-9][0-9]*$ ]] || { printf '%s\n' 'CODING_PRIMARY_PROBE_BLOCKED: attempts must be positive integer' >&2; exit 2; }
install -d -o openclaw-gateway -g openclaw-gateway -m 0755 "$out" "$out/verification" || exit 2
install -o openclaw-gateway -g openclaw-gateway -m 0755 "$root/verification/run-live-coding-fixture.sh" "$out/verification/run-live-coding-fixture.sh" || exit 2
: > "$out/results.jsonl"
: > "$out/progress.jsonl"

progress_event() {
  local event="$1" attempt="$2" rc="${3:-null}" duration="${4:-0}"
  jq -nc --arg event "$event" --argjson attempt "$attempt" --argjson total "$attempts" \
    --argjson exitCode "$rc" --argjson durationMs "$duration" \
    '{timestamp:(now|todateiso8601),event:$event,step:"coding-primary",attempt:$attempt,totalAttempts:$total,percent:(($attempt*100)/$total),exitCode:$exitCode,durationMs:$durationMs}' >> "$out/progress.jsonl"
  if [[ -t 2 ]]; then
    printf '\r\033[2K[benchmark] coding-primary model=%s %s attempt %s/%s' "$primary_model" "$event" "$attempt" "$attempts" >&2
  else
    printf '[benchmark] coding-primary model=%s %s attempt %s/%s\n' "$primary_model" "$event" "$attempt" "$attempts" >&2
  fi
}

for n in $(seq 1 "$attempts"); do
  attempt_dir="$out/attempt-$n"
  install -d -o openclaw-gateway -g openclaw-gateway -m 0755 "$attempt_dir"
  started="$(date +%s%3N)"
  progress_event STARTED "$n"
  runuser -u openclaw-gateway -- env \
    HOME=/var/lib/openclaw-gateway \
    OPENCLAW_STATE_DIR=/var/lib/openclaw-gateway \
    OPENCLAW_WORKSPACE_ROOT=/opt/openclaw-workspace \
    OPENCLAW_CONFIG_PATH=/etc/openclaw/openclaw.json \
    OPENCLAW_BROKER_SOCKET=/run/openclaw-broker/broker.sock \
    OPENCLAW_RUNTIME_ENTRYPOINT="$runtime" \
    OPENCLAW_CODING_MODEL="$primary_model" \
    OPENCLAW_CODING_DISABLE_FALLBACK=true \
    bash "$out/verification/run-live-coding-fixture.sh" "$attempt_dir" >"$attempt_dir/stdout" 2>"$attempt_dir/stderr" &
  pid=$!
  while kill -0 "$pid" 2>/dev/null; do
    now="$(date +%s%3N)"
    if [[ -t 2 ]]; then
      printf '\r\033[2K[benchmark] coding-primary model=%s RUNNING attempt %s/%s elapsed=%ss' "$primary_model" "$n" "$attempts" "$(((now-started)/1000))" >&2
    fi
    sleep 1
  done
  if wait "$pid"; then
    rc=0
  else
    rc=$?
  fi
  ended="$(date +%s%3N)"
  progress_event COMPLETED "$n" "$rc" "$((ended-started))"
  if [[ -s "$attempt_dir/result.json" ]]; then
    jq -nc --argjson attempt "$n" --argjson runnerExit "$rc" --argjson durationMs "$((ended-started))" \
      --slurpfile result "$attempt_dir/result.json" \
      '{attempt:$attempt,runnerExit:$runnerExit,durationMs:$durationMs,result:($result[0])}' >> "$out/results.jsonl"
  else
    jq -nc --argjson attempt "$n" --argjson runnerExit "$rc" --argjson durationMs "$((ended-started))" \
      '{attempt:$attempt,runnerExit:$runnerExit,durationMs:$durationMs,result:null}' >> "$out/results.jsonl"
  fi
done

jq -s --arg output "$out" --arg model "$primary_model" '
  {schemaVersion:1,mode:"coding-primary-only",model:$model,attempts:length,outputDir:$output,
   primaryPassCount:([.[]|select(.result.primaryPass==true)]|length),
   actualModels:([.[]|.result.model // "UNKNOWN"]|unique),
   modelMismatchCount:([.[]|select((.result.model // "UNKNOWN") != ($model|sub("^ollama/";"")))]|length),
   fallbackCount:([.[]|select((.result.retryFallback // false)==true)]|length),
   timeoutCount:([.[]|select((.result.timeout // false)==true)]|length),
   runnerFailureCount:([.[]|select(.runnerExit!=0)]|length),
   status:(if length>0 and all(.[]; .runnerExit==0 and (.result.model // "UNKNOWN")==($model|sub("^ollama/";"")) and .result.primaryPass==true and .result.criteriaPass==true and .result.retryFallback==false and .result.externalEffects==[] and .result.timeout==false) then "PASS" else "NEEDS_WORK" end),
   results:.}
' "$out/results.jsonl" > "$out/summary.json"
if [[ -t 2 ]]; then printf '\r\033[2K' >&2; fi
printf 'ARTIFACT_DIR=%s\n' "$out"
cat "$out/summary.json"
jq -e '.status=="PASS"' "$out/summary.json" >/dev/null
