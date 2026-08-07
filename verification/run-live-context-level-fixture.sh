#!/usr/bin/env bash
set -u -o pipefail
level="${1:-L1}"
out="${2:-/tmp/openclaw-context-${level}}"
case "$level" in L1) repetitions=100 ;; L2) repetitions=1400 ;; L3) repetitions=5000 ;; L4) repetitions=12000 ;; *) printf '%s\n' 'CONTEXT_LEVEL_BLOCKED: level must be L1-L4' >&2; exit 2 ;; esac
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
mkdir -p "$out" || exit 2
started="$(date +%s%3N)"
OPENCLAW_CONTEXT_FIXTURE_REPETITIONS="$repetitions" TMPDIR="${OPENCLAW_TEMP_DIR:-/tmp}" bash "$root/verification/run-live-context-fixture.sh" "$out/base" >"$out/context.stdout" 2>"$out/context.stderr"
rc=$?; duration=$(( $(date +%s%3N) - started ))
base_result="$out/base/result.json"
if [[ -r "$base_result" ]]; then
  jq --arg level "$level" --argjson repetitions "$repetitions" --argjson wrapperExitCode "$rc" --argjson wrapperDurationMs "$duration" '. + {level:$level,requestedRepetitions:$repetitions,wrapperExitCode:$wrapperExitCode,wrapperDurationMs:$wrapperDurationMs}' "$base_result" >"$out/result.json"
else
  jq -n --arg level "$level" --argjson repetitions "$repetitions" --argjson exitCode "$rc" --argjson durationMs "$duration" '{schemaVersion:1,mode:"context-level-fixture",transport:"gateway",level:$level,requestedRepetitions:$repetitions,verifierStatus:"BLOCKED",criteriaPass:false,formatPass:false,timeout:($exitCode==124 or $exitCode==137),externalEffects:[],execution:{exitCode:$exitCode,durationMs:$durationMs}}' >"$out/result.json"
fi
cat "$out/result.json"
[[ "$rc" == 0 ]] || exit 2
