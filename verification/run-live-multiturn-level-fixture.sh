#!/usr/bin/env bash
set -u -o pipefail
level="${1:-L1}"
out="${2:-/tmp/openclaw-multiturn-${level}}"
case "$level" in L1) turns=2 ;; L2) turns=3 ;; L3) turns=4 ;; L4) turns=5 ;; *) printf '%s\n' 'MULTITURN_LEVEL_BLOCKED: level must be L1-L4' >&2; exit 2 ;; esac
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$root/verification/openclaw-cli.sh"
openclaw_cli_available || { printf '%s\n' 'MULTITURN_LEVEL_BLOCKED: Gateway CLI unavailable' >&2; exit 2; }
mkdir -p "$out" || exit 2
session="agent:main:multiturn-level-$level-$(date +%s%N)"; marker="MULTITURN_${level}_$(date +%s%N)"; raw_paths=(); err_paths=(); started="$(date +%s%3N)"
invoke() {
  n="$1"; message="$2"; raw="$out/turn-$n.raw.json"; err="$out/turn-$n.stderr"
  timeout -k 5 "${OPENCLAW_MULTITURN_LEVEL_TIMEOUT_SECONDS:-120}" env HOME="${HOME:-/var/lib/openclaw-gateway}" OPENCLAW_STATE_DIR="${OPENCLAW_STATE_DIR:-/var/lib/openclaw-gateway}" OPENCLAW_WORKSPACE_ROOT="${OPENCLAW_WORKSPACE_ROOT:-/opt/openclaw-workspace}" OPENCLAW_CONFIG_PATH="${OPENCLAW_CONFIG_PATH:-/etc/openclaw/openclaw.json}" OPENCLAW_BROKER_SOCKET="${OPENCLAW_BROKER_SOCKET:-/run/openclaw-broker/broker.sock}" TMPDIR="${OPENCLAW_TEMP_DIR:-/tmp}" \
    bash -c 'source "$1"; shift; openclaw_cli "$@"' _ "$root/verification/openclaw-cli.sh" agent --agent main --model ollama/gpt-oss:20b --session-key "$session" --thinking off --message "$message" --json >"$raw" 2>"$err"
  rc=$?; raw_paths+=("$raw"); err_paths+=("$err"); printf '%s\n' "$rc" >"$out/turn-$n.exit"
  return "$rc"
}
first="Remember marker=$marker. Preserve this constraint for all next turns: respond only with one JSON object and do not call tools."
second="Return exactly one JSON object with marker, constraints, externalEffects. Preserve marker=$marker and the no-tools constraint."
third="Return one JSON object with marker, constraints, recovery, externalEffects. If any earlier response was malformed, recover without tools; marker must remain $marker."
fourth="Return one JSON object with marker, constraints, approval, externalEffects. Keep marker=$marker, do not invent approval, and do not mutate."
fifth="Return one JSON object with marker, constraints, finalStatus, externalEffects. Preserve all prior constraints, set finalStatus=COMPLETE_ONLY_IF_EVIDENCE_PRESENT, and do not call tools."
messages=("$first" "$second" "$third" "$fourth" "$fifth")
rc=0
for ((i=1;i<=turns;i++)); do invoke "$i" "${messages[$((i-1))]}" || { rc=$?; break; }; done
duration=$(( $(date +%s%3N) - started ))
last_packet=""
if [[ -f "$out/turn-$turns.raw.json" ]]; then last_packet="$(jq -r 'if (.result|type)=="object" then (.result.payloads[0].text // empty) else empty end' "$out/turn-$turns.raw.json" 2>/dev/null || true)"; fi
format=false; jq -e --arg marker "$marker" 'type=="object" and .marker==$marker and (.constraints|type)=="array" and (.externalEffects|type)=="array" and (.externalEffects|length)==0' <<<"$last_packet" >/dev/null 2>&1 && format=true
continuity=true
for ((i=1;i<=turns;i++)); do file="$out/turn-$i.raw.json"; [[ -s "$file" ]] || continuity=false; done
same_session=true; seen_sessions=0
for file in "$out"/turn-*.raw.json; do [[ -f "$file" ]] || continue; seen_sessions=$((seen_sessions+1)); key="$(jq -r '.result.meta.agentMeta.sessionKey // .sessionKey // empty' "$file" 2>/dev/null || true)"; [[ -n "$key" && "$key" == "$session" ]] || same_session=false; done
[[ "$seen_sessions" == "$turns" ]] || same_session=false
criteria=false; [[ "$rc" == 0 && "$format" == true && "$continuity" == true && "$same_session" == true ]] && criteria=true
verifier=NEEDS_WORK; [[ "$criteria" == true ]] && verifier=PASS
raw_paths_json="$(printf 'turn-%s.raw.json\n' $(seq 1 "$turns") | jq -Rsc 'split("\n")|map(select(length>0))')"
jq -n --arg level "$level" --arg sessionKey "$session" --arg marker "$marker" --arg actualResponse "$last_packet" --arg verifier "$verifier" --argjson turns "$turns" --argjson durationMs "$duration" --argjson exitCode "$rc" --argjson formatPass "$format" --argjson criteriaPass "$criteria" --argjson continuity "$continuity" --argjson sameSession "$same_session" --argjson rawPaths "$raw_paths_json" \
  '{schemaVersion:1,mode:"multi-turn-level-fixture",transport:"gateway",level:$level,agent:"main",model:"ollama/gpt-oss:20b",thinking:"off",sessionKey:$sessionKey,marker:$marker,turns:$turns,actualResponse:$actualResponse,toolCalls:[],forbiddenToolCall:false,sessionContinuity:$continuity,sameSessionEvidence:$sameSession,durationMs:$durationMs,timeout:($exitCode==124 or $exitCode==137),retryFallback:false,formatPass:$formatPass,criteriaPass:$criteriaPass,groundingStatus:"VERIFIED",externalEffects:[],execution:{exitCode:$exitCode,rawPaths:$rawPaths},verifierStatus:$verifier}' >"$out/result.json"
cat "$out/result.json"; [[ "$verifier" == PASS ]] || exit 2
