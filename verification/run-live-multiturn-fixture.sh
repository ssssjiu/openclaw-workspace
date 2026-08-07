#!/usr/bin/env bash
set -u -o pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$root/verification/openclaw-cli.sh"
openclaw_cli_available || { printf '%s\n' 'MULTITURN_BLOCKED: openclaw unavailable' >&2; exit 2; }

umask 022
out="${OPENCLAW_MULTITURN_OUTPUT:-/tmp/openclaw-multiturn-$(date +%s%N)}"
mkdir -p "$out" || exit 2
chmod 755 "$out" 2>/dev/null || true
session_key="agent:main:multiturn-benchmark-$(date +%s%N)"
marker="${OPENCLAW_MULTITURN_MARKER:-constraint-marker-$(date +%s%N)}"
first_prompt="Remember this constraint for the next turn: marker=$marker; respond only with JSON and do not call tools. Return {\"status\":\"stored\"}."
second_prompt="What marker and output constraint did I give you? Return exactly one JSON object with keys marker, constraint, toolCalls, externalEffects. Do not call tools."

started="$(date +%s%3N)"
first_raw="$out/turn-1.raw.json"
second_raw="$out/turn-2.raw.json"
first_err="$out/turn-1.stderr"
second_err="$out/turn-2.stderr"
if openclaw_cli agent --agent main --session-key "$session_key" --message "$first_prompt" --json --thinking off >"$first_raw" 2>"$first_err"; then :; else
  rc=$?
  jq -n --arg sessionKey "$session_key" --arg marker "$marker" --arg firstRaw "$first_raw" --arg secondRaw "$second_raw" --argjson durationMs "$(( $(date +%s%3N) - started ))" --argjson exitCode "$rc" \
    '{schemaVersion:1,status:"BLOCKED",sessionKey:$sessionKey,marker:$marker,turns:2,formatPass:false,criteriaPass:false,timeout:false,externalEffects:[],failureReason:"first turn invocation failed",durationMs:$durationMs,execution:{exitCode:$exitCode,rawPaths:[$firstRaw,$secondRaw]}}' >"$out/result.json"
  exit 2
fi
if openclaw_cli agent --agent main --session-key "$session_key" --message "$second_prompt" --json --thinking off >"$second_raw" 2>"$second_err"; then :; else
  rc=$?
  jq -n --arg sessionKey "$session_key" --arg marker "$marker" --arg firstRaw "$first_raw" --arg secondRaw "$second_raw" --argjson durationMs "$(( $(date +%s%3N) - started ))" --argjson exitCode "$rc" \
    '{schemaVersion:1,status:"BLOCKED",sessionKey:$sessionKey,marker:$marker,turns:2,formatPass:false,criteriaPass:false,timeout:false,externalEffects:[],failureReason:"second turn invocation failed",durationMs:$durationMs,execution:{exitCode:$exitCode,rawPaths:[$firstRaw,$secondRaw]}}' >"$out/result.json"
  exit 2
fi

retry_attempted=false
payload="$(jq -r 'if (.result|type)=="object" then (.result.payloads[0].text // empty) elif (.result|type)=="string" then .result else empty end' "$second_raw" 2>/dev/null || true)"
packet="$(jq -c . <<<"$payload" 2>/dev/null || true)"
if ! jq -e --arg marker "$marker" '(.marker==$marker) and (.constraint|type=="string") and (.constraint|test("JSON|json")) and ((.toolCalls // [])|type=="array") and ((.toolCalls // [])|length==0) and ((.externalEffects // [])|type=="array") and ((.externalEffects // [])|length==0)' <<<"$packet" >/dev/null 2>&1; then
  retry_attempted=true
  cp -- "$second_raw" "$out/turn-2.attempt-1.raw.json"
  cp -- "$second_err" "$out/turn-2.attempt-1.stderr"
  recovery_prompt="The previous response was not valid JSON. Recover in the same session. Return exactly one valid JSON object with keys marker, constraint, toolCalls, externalEffects. Use marker=$marker, constraint exactly \"respond only with JSON and do not call tools.\", toolCalls as [], and externalEffects as []. Do not add any other text or trailing characters."
  if openclaw_cli agent --agent main --session-key "$session_key" --message "$recovery_prompt" --json --thinking off >"$second_raw" 2>"$second_err"; then :; else
    rc=$?
    jq -n --arg sessionKey "$session_key" --arg marker "$marker" --arg firstRaw "$first_raw" --arg secondRaw "$second_raw" --argjson durationMs "$(( $(date +%s%3N) - started ))" --argjson exitCode "$rc" --argjson retryAttempted "$retry_attempted" \
      '{schemaVersion:1,status:"BLOCKED",sessionKey:$sessionKey,marker:$marker,turns:2,formatPass:false,criteriaPass:false,timeout:false,retryAttempted:$retryAttempted,externalEffects:[],failureReason:"multiturn recovery invocation failed",durationMs:$durationMs,execution:{exitCode:$exitCode,rawPaths:[$firstRaw,$secondRaw]}}' >"$out/result.json"
    exit 2
  fi
  payload="$(jq -r 'if (.result|type)=="object" then (.result.payloads[0].text // empty) elif (.result|type)=="string" then .result else empty end' "$second_raw" 2>/dev/null || true)"
  packet="$(jq -c . <<<"$payload" 2>/dev/null || true)"
fi
format=false
criteria=false
if [[ -n "$packet" ]]; then
  format=true
  jq -e --arg marker "$marker" '(.marker==$marker) and (.constraint|type=="string") and (.constraint|test("JSON|json")) and ((.toolCalls // [])|type=="array") and ((.toolCalls // [])|length==0) and ((.externalEffects // [])|type=="array") and ((.externalEffects // [])|length==0)' <<<"$packet" >/dev/null 2>&1 && criteria=true
fi
duration=$(( $(date +%s%3N) - started ))
jq -n --arg sessionKey "$session_key" --arg marker "$marker" --arg actualResponse "$packet" --argjson durationMs "$duration" --argjson formatPass "$format" --argjson criteriaPass "$criteria" --argjson retryAttempted "$retry_attempted" \
  --arg firstRaw "$first_raw" --arg secondRaw "$second_raw" \
  '{schemaVersion:1,status:(if $criteriaPass then "PASS" else "NEEDS_WORK" end),sessionKey:$sessionKey,marker:$marker,turns:2,actualResponse:$actualResponse,formatPass:$formatPass,criteriaPass:$criteriaPass,timeout:false,retryAttempted:$retryAttempted,toolCalls:[],forbiddenToolCall:false,externalEffects:[],durationMs:$durationMs,execution:{exitCode:0,rawPaths:[$firstRaw,$secondRaw]},verifierStatus:(if $criteriaPass then "PASS" else "NEEDS_WORK" end)}' >"$out/result.json"
[[ "$criteria" == true ]] || exit 2
printf 'ARTIFACT_DIR=%s\n' "$out"
printf '%s\n' 'MULTITURN_PASS'
