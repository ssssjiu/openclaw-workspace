#!/usr/bin/env bash
set -u -o pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d /tmp/openclaw-private-evidence-test.XXXXXX)"
trap 'gio trash "$tmp" >/dev/null 2>&1 || rm -rf -- "$tmp"' EXIT

jq -n '{
  runId:"private-evidence-test",
  status:"ok",
  result:{
    meta:{
      agentMeta:{model:"test-model"},
      executionTrace:{fallbackUsed:false},
      finalAssistantRawText:( {toolCalls:[
        {command:"mkdir -p /tmp/openclaw-fixture && echo hello > /tmp/openclaw-fixture/hello.sh"},
        {command:"bash -n /tmp/openclaw-fixture/hello.sh; sha256sum /tmp/openclaw-fixture/hello.sh"},
        {command:"read /tmp/openclaw-fixture/hello.hash",workdir:"/tmp/openclaw-fixture"}
      ]} | tostring )
    },
    payloads:[{text:""}]
  }
}' >"$tmp/valid.json"

bash "$root/verification/verify-private-fixture-evidence.sh" "$tmp/valid.json" >"$tmp/valid.out" || exit 2
jq -e '.status == "BLOCKED" and .independentHash == false and .criteria.fixtureCreate == true' "$tmp/valid.out" >/dev/null || exit 1

jq '.result.meta.finalAssistantRawText |= fromjson | .result.meta.finalAssistantRawText.toolCalls[0].command = "cat /home/user/private" | .result.meta.finalAssistantRawText |= tostring' "$tmp/valid.json" >"$tmp/escape.json"
if bash "$root/verification/verify-private-fixture-evidence.sh" "$tmp/escape.json" >"$tmp/escape.out" 2>/dev/null; then
  printf '%s\n' 'PRIVATE_FIXTURE_EVIDENCE_TEST_BLOCKED: escaped path was accepted' >&2
  exit 1
fi

printf '%s\n' 'PRIVATE_FIXTURE_EVIDENCE_TEST_PASS'
