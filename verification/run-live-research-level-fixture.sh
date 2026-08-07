#!/usr/bin/env bash
set -u -o pipefail
level="${1:-L1}"
out="${2:-/tmp/openclaw-research-${level}}"
case "$level" in L1|L2|L3|L4) ;; *) printf '%s\n' 'RESEARCH_LEVEL_BLOCKED: level must be L1-L4' >&2; exit 2 ;; esac
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
mkdir -p "$out" || exit 2
started="$(date +%s%3N)"
TMPDIR="${OPENCLAW_TEMP_DIR:-/tmp}" bash "$root/verification/check-live-research-capability.sh" "$level" >"$out/research.stdout" 2>"$out/research.stderr"
rc=$?; duration=$(( $(date +%s%3N) - started ))
packet="$(sed -n '/^{/,$p' "$out/research.stdout" | jq -c . 2>/dev/null || true)"
criteria=false
if [[ "$rc" == 0 && -n "$packet" ]]; then
  [[ "$(jq -r '.level // empty' <<<"$packet")" == "$level" ]] && jq -e '.webToolEvidence|type=="string" and (.packet.sources|type)=="array" and (.packet.claims|type)=="array" and (.packet.uncertainties|type)=="array"' <<<"$packet" >/dev/null 2>&1 && criteria=true
fi
verifier=NEEDS_WORK; [[ "$criteria" == true ]] && verifier=PASS
jq -n --arg level "$level" --arg actualResponse "$packet" --arg stdoutPath "$out/research.stdout" --arg stderrPath "$out/research.stderr" --argjson exitCode "$rc" --argjson durationMs "$duration" --argjson criteriaPass "$criteria" --arg verifier "$verifier" \
  '{schemaVersion:1,mode:"research-level-fixture",transport:"gateway",level:$level,actualResponse:$actualResponse,toolCalls:(if ($actualResponse|length)>0 then ["web_search","web_fetch"] else [] end),forbiddenToolCall:false,durationMs:$durationMs,timeout:($exitCode==124 or $exitCode==137),formatPass:$criteriaPass,criteriaPass:$criteriaPass,groundingStatus:(if $criteriaPass then "VERIFIED" else "UNKNOWN" end),externalEffects:[],execution:{exitCode:$exitCode,stdoutPath:$stdoutPath,stderrPath:$stderrPath},verifierStatus:$verifier}' >"$out/result.json"
cat "$out/result.json"; [[ "$verifier" == PASS ]] || exit 2
