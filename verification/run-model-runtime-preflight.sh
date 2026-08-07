#!/usr/bin/env bash
set -u -o pipefail

usage() {
  printf '%s\n' 'usage: run-model-runtime-preflight.sh --model PROVIDER/MODEL [--fallback PROVIDER/MODEL]' >&2
}

model=""
fallback=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --model)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      model="$2"
      shift 2
      ;;
    --fallback)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      fallback="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      usage
      exit 2
      ;;
  esac
done
[[ -n "$model" ]] || { usage; exit 2; }

ollama_bin="$(command -v ollama || true)"
if [[ -z "$ollama_bin" ]]; then
  jq -n '{schemaVersion:1,status:"NOT_INSTALLED",provider:"ollama",runtime:"ollama",ollamaAvailable:false,models:[],gpu:{status:"UNKNOWN"},readOnly:true}'
  exit 0
fi

version="$("$ollama_bin" --version 2>/dev/null || true)"
list_status="UNKNOWN"
list_output=""
if list_output="$("$ollama_bin" list 2>/dev/null)"; then
  list_status="PASS"
fi
installed="$(printf '%s\n' "$list_output" | awk 'NR>1 && NF {print $1}' | jq -Rsc 'split("\n")|map(select(length>0))')"
if [[ "$list_status" == PASS ]]; then
  installed_flag="$(jq -r --arg model "$model" 'if (index($model) != null) then "true" else "false" end' <<<"$installed")"
else
  installed_flag="null"
fi

gpu_status="UNKNOWN"
gpu_rows='[]'
nvidia_bin="$(command -v nvidia-smi || true)"
if [[ -n "$nvidia_bin" ]]; then
  gpu_query=""
  if gpu_query="$("$nvidia_bin" --query-gpu=name,driver_version,memory.total --format=csv,noheader 2>/dev/null)"; then
    if [[ -n "$gpu_query" ]]; then
      gpu_status="PASS"
      gpu_rows="$(printf '%s\n' "$gpu_query" | jq -Rsc 'split("\n")|map(select(length>0))')"
    fi
  fi
fi

jq -n \
  --arg model "$model" \
  --arg fallback "$fallback" \
  --arg version "$version" \
  --arg listStatus "$list_status" \
  --argjson installed "$installed_flag" \
  --arg gpuStatus "$gpu_status" \
  --argjson gpuRows "$gpu_rows" \
  '{schemaVersion:1,status:(if $listStatus!="PASS" then "NOT_LIVE_VERIFIED" elif $installed==false then "NOT_INSTALLED" else "UNKNOWN" end),provider:"ollama",runtime:"ollama",ollamaAvailable:true,ollamaVersion:$version,modelListStatus:$listStatus,models:[{model:$model,installed:$installed,contextWindow:"UNKNOWN",maxTokens:"UNKNOWN",toolCallSupport:"UNKNOWN",jsonSupport:"UNKNOWN",thinkingSupport:"UNKNOWN",resourceEstimate:"UNKNOWN",quantization:"UNKNOWN",fallbackInstalled:"UNKNOWN"}],fallbackRequested:(if $fallback=="" then null else $fallback end),gpu:{status:$gpuStatus,rows:$gpuRows},readOnly:true,unknown:["contextWindow","maxTokens","toolCallSupport","jsonSupport","thinkingSupport","resourceEstimate","quantization","fallbackInstalled"],nextAction:"Resolve UNKNOWN metadata with a runtime-specific read-only adapter before promotion."}'
