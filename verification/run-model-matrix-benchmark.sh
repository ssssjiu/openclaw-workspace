#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
out="/tmp/openclaw-model-matrix"
tier="T2"
models=()
all_installed=false
while (($#)); do
  case "$1" in
    --model) models+=("${2:-}"); shift 2 ;;
    --all-installed) all_installed=true; shift ;;
    --tier) tier="${2:-}"; shift 2 ;;
    --output) out="${2:-}"; shift 2 ;;
    --help) printf '%s\n' 'usage: run-model-matrix-benchmark.sh (--model PROVIDER/MODEL | --all-installed) [--tier T2|T3] [--output DIR]'; exit 0 ;;
    *) printf 'MODEL_MATRIX_BLOCKED: unknown argument %s\n' "$1" >&2; exit 2 ;;
  esac
done
[[ "$tier" == T2 || "$tier" == T3 ]] || { printf '%s\n' 'MODEL_MATRIX_BLOCKED: tier must be T2 or T3' >&2; exit 2; }
if [[ "$all_installed" == true && -x "$(command -v ollama 2>/dev/null || true)" ]]; then
  while IFS= read -r name; do [[ -n "$name" ]] && models+=("ollama/$name"); done < <(ollama list 2>/dev/null | awk 'NR>1 && NF{print $1}')
fi
mkdir -p "$out" || exit 2
if ((${#models[@]}==0)); then
  jq -n --arg tier "$tier" '{schemaVersion:1,mode:"model-matrix",tier:$tier,status:"NOT_LIVE_VERIFIED",models:[],externalEffects:[],nextAction:"provide an installed model list or live Ollama endpoint; do not treat this as PASS"}' >"$out/result.json"
  cat "$out/result.json"; exit 2
fi
results=(); overall=PASS
for model in "${models[@]}"; do
  safe="${model//\//_}"; model_out="$out/$safe"
  mkdir -p "$model_out"
  if bash "$root/verification/run-model-smoke-matrix.sh" --model "$model" --output "$model_out" >"$model_out.stdout" 2>"$model_out.stderr"; then
    result="$(cat "$model_out/result.json")"
  else
    overall=NEEDS_WORK
    result="$(if [[ -f "$model_out/result.json" ]]; then cat "$model_out/result.json"; else jq -n --arg model "$model" '{model:$model,status:"UNKNOWN"}'; fi)"
  fi
  results+=("$result")
done
jq -n --arg tier "$tier" --arg status "$overall" --argjson results "$(printf '%s\n' "${results[@]}" | jq -s .)" \
  '{schemaVersion:1,mode:"model-matrix",tier:$tier,status:$status,results:$results,comparison:{comparable:false,reason:"smoke and full results are not interchangeable; fixed runtime conditions and independent verification are required"},externalEffects:[],nextAction:(if $status=="PASS" then "run required full L1-L4 functional and performance matrix" else "classify each model failure as NOT_INSTALLED, RESOURCE_BLOCKED, NOT_LIVE_VERIFIED, or capability/runtime defect" end)}' >"$out/result.json"
cat "$out/result.json"
[[ "$overall" == PASS ]] || exit 2
