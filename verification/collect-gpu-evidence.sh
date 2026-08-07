#!/usr/bin/env bash
set -u -o pipefail
out="${1:-/tmp/openclaw-gpu-evidence}"
mkdir -p "$out" || exit 2
started="$(date +%s%3N)"; status=UNKNOWN; gpu_count=null; rows='[]'; stderr="$out/nvidia-smi.stderr"
if command -v nvidia-smi >/dev/null 2>&1; then
  if nvidia-smi --query-gpu=index,name,driver_version,memory.total,memory.used,temperature.gpu,power.limit --format=csv,noheader,nounits >"$out/nvidia-smi.csv" 2>"$stderr"; then
    gpu_count="$(awk 'NF{n++} END{print n+0}' "$out/nvidia-smi.csv")"
    rows="$(jq -Rsc 'split("\n") | map(select(length>0) | split(", ") | {index:.[0],name:.[1],driverVersion:.[2],vramTotalMiB:.[3],vramUsedMiB:.[4],temperatureC:.[5],powerLimitW:.[6]})' "$out/nvidia-smi.csv")"; status=VERIFIED
  fi
else
  printf '%s\n' 'nvidia-smi unavailable' >"$stderr"
fi
ended="$(date +%s%3N)"
jq -n --arg status "$status" --arg stderrPath "$stderr" --argjson gpuCount "$gpu_count" --argjson rows "$rows" --argjson durationMs "$((ended-started))" \
  '{schemaVersion:1,mode:"gpu-evidence",status:$status,gpuCount:$gpuCount,gpus:$rows,gpuAssignment:null,gpuPlacement:null,tensorParallel:null,dataParallel:null,concurrency:null,vramBefore:null,vramPeak:null,vramAfter:null,cuda:null,rocm:null,metal:null,vulkan:null,thermalThrottling:null,powerLimit:null,execution:{durationMs:$durationMs,stderrPath:$stderrPath},readOnly:true,nextAction:(if $status=="VERIFIED" then "plan serialized or isolated benchmark assignments" else "GPU evidence unavailable; keep performance status UNKNOWN/RESOURCE_BLOCKED" end)}' >"$out/result.json"
cat "$out/result.json"; [[ "$status" == VERIFIED ]] || exit 2
