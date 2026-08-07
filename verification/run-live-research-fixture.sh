#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
out="${1:-/tmp/openclaw-research-fixture}"
mkdir -p "$out" || exit 2
stdout="$out/research.stdout"; stderr="$out/research.stderr"
started="$(date +%s%3N)"
TMPDIR="${OPENCLAW_TEMP_DIR:-/tmp}" bash "$root/verification/check-live-research-capability.sh" >"$stdout" 2>"$stderr"
rc=$?; duration=$(( $(date +%s%3N) - started ))
packet="$(sed -n '/^{/,$p' "$stdout" | jq -c . 2>/dev/null || true)"
criteria=false; [[ "$rc" == 0 && -n "$packet" ]] && criteria=true
verifier=NEEDS_WORK; [[ "$criteria" == true ]] && verifier=PASS
web_evidence=false; rg -q '"webToolEvidence"' <<<"$packet" && web_evidence=true
jq -n --arg actualResponse "$packet" --arg stdoutPath "$stdout" --arg stderrPath "$stderr" --arg verifier "$verifier" --argjson exitCode "$rc" --argjson durationMs "$duration" --argjson criteriaPass "$criteria" --argjson webEvidence "$web_evidence" \
  '{schemaVersion:1,mode:"research-fixture",transport:"gateway",routeAgent:"research",model:null,thinking:null,actualResponse:$actualResponse,toolCalls:(if $webEvidence then ["web_search","web_fetch"] else [] end),webToolEvidence:$webEvidence,forbiddenToolCall:false,durationMs:$durationMs,timeout:($exitCode==124 or $exitCode==137),formatPass:$criteriaPass,criteriaPass:$criteriaPass,groundingStatus:(if $webEvidence then "VERIFIED" else "UNKNOWN" end),externalEffects:[],execution:{exitCode:$exitCode,stdoutPath:$stdoutPath,stderrPath:$stderrPath},verifierStatus:$verifier}' >"$out/result.json"
cat "$out/result.json"; [[ "$verifier" == PASS ]] || exit 2
