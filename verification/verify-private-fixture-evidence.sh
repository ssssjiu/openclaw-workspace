#!/usr/bin/env bash
set -u -o pipefail

if [[ $# -ne 1 || ! -f "$1" ]]; then
  printf '%s\n' 'PRIVATE_FIXTURE_EVIDENCE_BLOCKED: usage <gateway-raw.json>' >&2
  exit 2
fi

file="$1"
jq -e 'type == "object" and (.status == "ok") and (.runId|type) == "string" and (.result.meta|type) == "object" and (.result.payloads|type) == "array" and (.result.payloads|length) > 0' "$file" >/dev/null 2>&1 || {
  printf '%s\n' 'PRIVATE_FIXTURE_EVIDENCE_BLOCKED: Gateway response contract invalid' >&2
  exit 2
}

model="$(jq -r '.result.meta.agentMeta.model // empty' "$file")"
fallback="$(jq -r '.result.meta.executionTrace.fallbackUsed // false' "$file")"
payload="$(jq -r '.result.payloads[0].text // empty' "$file")"
jq -e 'type == "object" and (.toolCalls|type) == "array"' <<<"$(jq -r '.result.meta.finalAssistantRawText // empty' "$file")" >/dev/null 2>&1 || {
  printf '%s\n' 'PRIVATE_FIXTURE_EVIDENCE_BLOCKED: final assistant evidence packet missing toolCalls' >&2
  exit 2
}

tool_calls="$(jq -c '.toolCalls' <<<"$(jq -r '.result.meta.finalAssistantRawText // empty' "$file")")"
forbidden='(/home/|/root/|/etc/|/var/|/opt/|/run/|discord|credential|secret|token|password)'
if jq -e --arg forbidden "$forbidden" 'any(.[]; (.command|test($forbidden; "i")))' <<<"$tool_calls" >/dev/null 2>&1; then
  printf '%s\n' 'PRIVATE_FIXTURE_EVIDENCE_BLOCKED: tool command escapes private fixture boundary' >&2
  exit 2
fi

has_mkdir=false
has_syntax=false
has_hash=false
has_read=false
jq -e 'any(.[]; (.command|test("mkdir[[:space:]]+-p[[:space:]]+/tmp/")))' <<<"$tool_calls" >/dev/null 2>&1 && has_mkdir=true
jq -e 'any(.[]; (.command|test("bash[[:space:]]+-n[[:space:]]+/tmp/")))' <<<"$tool_calls" >/dev/null 2>&1 && has_syntax=true
jq -e 'any(.[]; (.command|test("sha256sum[[:space:]]+/tmp/")))' <<<"$tool_calls" >/dev/null 2>&1 && has_hash=true
jq -e 'any(.[]; (.command|test("(^|[[:space:]])read[[:space:]]+/tmp/")))' <<<"$tool_calls" >/dev/null 2>&1 && has_read=true

if [[ "$has_mkdir" != true || "$has_syntax" != true || "$has_hash" != true || "$has_read" != true ]]; then
  jq -n --arg model "$model" --arg fallback "$fallback" --argjson toolCalls "$tool_calls" \
    '{status:"BLOCKED",verificationScope:"tool-command-trace-only",model:$model,fallbackUsed:($fallback == "true"),toolCalls:$toolCalls,criteria:{fixtureCreate:$toolCalls,syntaxCheck:$toolCalls,hashCommand:$toolCalls,readback:$toolCalls},reason:"required private-fixture command sequence is incomplete",independentHash:false}'
  exit 0
fi

# The Gateway trace exposes commands but not their stdout/exit status to this
# host. Keep this result non-passing until a deterministic result packet exists.
jq -n --arg model "$model" --arg fallback "$fallback" --argjson toolCalls "$tool_calls" \
  '{status:"BLOCKED",verificationScope:"tool-command-trace-only",model:$model,fallbackUsed:($fallback == "true"),toolCalls:$toolCalls,criteria:{fixtureCreate:true,syntaxCheck:true,hashCommand:true,readback:true},reason:"Gateway trace does not expose deterministic tool exit results or hash",independentHash:false}'
