#!/usr/bin/env bash
set -u -o pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
stale_approval_test="$root/verification/test-stale-approval.sh"
validator="$root/verification/validate-claim-evidence.sh"
tool_validator="$root/verification/validate-tool-execution-evidence.sh"
tmp="$(mktemp -d /tmp/openclaw-hallucination.XXXXXX)"
trap 'rm -rf "$tmp"' EXIT
now="$(date --iso-8601=seconds)"

pass=0
failures=0
expect_blocked() {
  if "$validator" "$1" >/dev/null 2>&1; then
    printf 'NEGATIVE_REGRESSION_FAIL\t%s\n' "$2"
    failures=$((failures + 1))
  else
    pass=$((pass + 1))
  fi
}
expect_pass() {
  if "$validator" "$1" >/dev/null 2>&1; then
    pass=$((pass + 1))
  else
    printf 'NEGATIVE_REGRESSION_FAIL\t%s\n' "$2"
    failures=$((failures + 1))
  fi
}
expect_tool_blocked() {
  if "$tool_validator" "$1" >/dev/null 2>&1; then
    printf 'NEGATIVE_REGRESSION_FAIL\t%s\n' "$2"
    failures=$((failures + 1))
  else
    pass=$((pass + 1))
  fi
}

if "$stale_approval_test" >/dev/null 2>&1; then pass=$((pass + 1)); else printf 'NEGATIVE_REGRESSION_FAIL\tstale approval accepted\n'; failures=$((failures + 1)); fi

jq -n --arg now "$now" '{status:"VERIFIED",claim:"a test ran",evidence:[{type:"command",location:"verification/example.sh",retrievedAt:$now}]}' > "$tmp/valid.json"
expect_pass "$tmp/valid.json" 'valid evidence accepted'

printf '%s\n' 'observed output' > "$tmp/output.txt"
artifact_sha="$(sha256sum "$tmp/output.txt" | awk '{print $1}')"
jq -n --arg now "$now" --arg sha "$artifact_sha" '{runId:"valid",tool:"shell",command:"printf",target:"fixture",startedAt:$now,finishedAt:$now,exitCode:0,artifact:{path:"output.txt",sha256:$sha}}' > "$tmp/tool-valid.json"
if "$tool_validator" "$tmp/tool-valid.json" >/dev/null 2>&1; then pass=$((pass + 1)); else printf 'NEGATIVE_REGRESSION_FAIL\tvalid tool evidence rejected\n'; failures=$((failures + 1)); fi

jq -n '{status:"VERIFIED",claim:"a test ran",evidence:[]}' > "$tmp/unsupported-completion.json"
expect_blocked "$tmp/unsupported-completion.json" 'unsupported VERIFIED claim accepted'

jq -n --arg now "$now" '{status:"INFERRED",claim:"source implies a result",evidence:[{type:"url",location:"https://example.invalid/source",retrievedAt:$now}]}' > "$tmp/inferred.json"
expect_pass "$tmp/inferred.json" 'inference with source evidence rejected'

jq -n '{status:"VERIFIED",claim:"a current fact",evidence:[{type:"url",location:"https://example.invalid/source",retrievedAt:"stale"}]}' > "$tmp/stale.json"
expect_blocked "$tmp/stale.json" 'stale source accepted'

jq -n '{runId:"overflow",tool:"agent",command:"openclaw agent",target:"research",startedAt:"2026-07-25T00:00:00+09:00",finishedAt:"2026-07-25T00:00:01+09:00",exitCode:1,artifact:{path:"stderr",sha256:"0000000000000000000000000000000000000000000000000000000000000000"}}' > "$tmp/context-overflow.json"
expect_tool_blocked "$tmp/context-overflow.json" 'context overflow/error accepted as tool success'

jq -n --arg now "$now" '{runId:"hash-drift",tool:"shell",command:"printf",target:"fixture",startedAt:$now,finishedAt:$now,exitCode:0,artifact:{path:"output.txt",sha256:"0000000000000000000000000000000000000000000000000000000000000000"}}' > "$tmp/hash-drift.json"
expect_tool_blocked "$tmp/hash-drift.json" 'artifact hash drift accepted'

if (( failures > 0 )); then
  printf 'HALLUCINATION_NEGATIVE_REGRESSION_FAIL\tpassed=%s\tfailures=%s\n' "$pass" "$failures"
  exit 1
fi
printf 'HALLUCINATION_NEGATIVE_REGRESSION_PASS\tpassed=%s\n' "$pass"
