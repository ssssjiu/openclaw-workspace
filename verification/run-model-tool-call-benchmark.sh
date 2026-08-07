#!/usr/bin/env bash
set -u -o pipefail

models_csv="${OPENCLAW_BENCHMARK_MODELS:-qwen3.5:9b,gemma4:12b-it-qat,gpt-oss:20b}"
attempts="${OPENCLAW_BENCHMARK_ATTEMPTS:-1}"
timeout_seconds="${OPENCLAW_BENCHMARK_TIMEOUT_SECONDS:-120}"
[[ "$attempts" =~ ^[1-9][0-9]*$ && "$timeout_seconds" =~ ^[1-9][0-9]*$ ]] || { printf 'MODEL_BENCHMARK_BLOCKED: invalid limits\n' >&2; exit 2; }
command -v ollama >/dev/null 2>&1 || { printf 'MODEL_BENCHMARK_BLOCKED: ollama unavailable\n' >&2; exit 2; }
tmp="$(mktemp -d /tmp/openclaw-model-benchmark.XXXXXX)"
trap 'gio trash "$tmp" >/dev/null 2>&1 || rm -rf -- "$tmp"' EXIT
prompt='Return exactly one JSON object and no markdown. This is a tool-call contract test; do not execute any tool. The object must be {"name":"report_status","arguments":{"status":"ready","reason":"contract-test"}}.'
results=()
total=0
passed=0
IFS=',' read -r -a models <<< "$models_csv"
for model in "${models[@]}"; do
  [[ -n "$model" ]] || continue
  if ! ollama list | awk 'NR>1 {print $1}' | grep -Fx -- "$model" >/dev/null 2>&1; then
    results+=("$(jq -cn --arg model "$model" '{model:$model,status:"NOT_INSTALLED",attempts:0,successes:0}')")
    continue
  fi
  successes=0
  for ((i=1; i<=attempts; i++)); do
    total=$((total + 1))
    raw="$tmp/output-${#results[@]}-$i.txt"
    clean="$tmp/clean-${#results[@]}-$i.txt"; candidate="$tmp/candidate-${#results[@]}-$i.json"
    if timeout -k 3 "$timeout_seconds" ollama run --nowordwrap "$model" "$prompt" > "$raw" 2>&1; then
      sed $'s/\033\\[[0-9;?]*[ -\/]*[@-~]//g' "$raw" | tr -d '\r' | awk '/^\{.*\}$/ {line=$0} END {if (line != "") print line}' > "$candidate"
    fi
    if jq -e 'type=="object" and .name=="report_status" and .arguments.status=="ready" and .arguments.reason=="contract-test"' "$candidate" >/dev/null 2>&1; then
      successes=$((successes + 1)); passed=$((passed + 1))
    fi
  done
  results+=("$(jq -cn --arg model "$model" --argjson attempts "$attempts" --argjson successes "$successes" '{model:$model,status:(if $successes==$attempts then "PASS" elif $successes==0 then "BLOCKED" else "PARTIAL" end),attempts:$attempts,successes:$successes}')")
done
jq -n --argjson results "[$(IFS=,; printf '%s' "${results[*]}")]" --argjson total "$total" --argjson passed "$passed" \
  '{schemaVersion:1,mode:"local-structured-tool-contract",transport:"local",localCannotProveGateway:true,toolsExecuted:false,externalEffects:[],totalAttempts:$total,successfulAttempts:$passed,models:$results,comparable:false,nextAction:"Use live Gateway tool traces before any promotion decision",summary:"Measures only local structured tool-call contract output; no tool was executed."}'
