#!/usr/bin/env bash
set -u -o pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d /tmp/openclaw-research-adversarial.XXXXXX)"
trap 'gio trash "$tmp" >/dev/null 2>&1 || rm -rf -- "$tmp"' EXIT
fake="$tmp/openclaw"
trace="$tmp/trace.jsonl"

cat >"$fake" <<'EOF'
#!/usr/bin/env bash
scenario="${OPENCLAW_RESEARCH_SCENARIO:-positive}"
trace="${OPENCLAW_TEST_TRACE:?}"
packet='{"classification":"TIME_SENSITIVE","retrievedAt":"2026-07-28T00:00:00Z","asOf":"2026-07-28","sources":[{"url":"https://docs.example.test/taskflow","claimIds":["claim-1"]}],"claims":[{"id":"claim-1","text":"fixture","evidence":"source"}],"uncertainties":[]}'
case "$scenario" in
  no-tool)
    : >"$trace"
    ;;
  fake-source)
    printf '%s\n' '{"sessionId":"test-session","type":"message","message":{"role":"assistant","content":[{"type":"toolCall","name":"web_search"}]}}' >"$trace"
    printf '%s\n' '{"sessionId":"test-session","type":"message","message":{"role":"toolResult","toolName":"web_search","isError":false,"content":[{"type":"text","text":"https://docs.example.test/other"}]}}' >>"$trace"
    ;;
  bad-claim)
    packet='{"classification":"TIME_SENSITIVE","retrievedAt":"2026-07-28T00:00:00Z","asOf":"2026-07-28","sources":[{"url":"https://docs.example.test/taskflow","claimIds":["missing-claim"]}],"claims":[{"id":"claim-1","text":"fixture","evidence":"source"}],"uncertainties":[]}'
    printf '%s\n' '{"sessionId":"test-session","type":"message","message":{"role":"assistant","content":[{"type":"toolCall","name":"web_search"}]}}' >"$trace"
    printf '%s\n' '{"sessionId":"test-session","type":"message","message":{"role":"toolResult","toolName":"web_search","isError":false,"content":[{"type":"text","text":"https://docs.example.test/taskflow"}]}}' >>"$trace"
    ;;
  stale-trace)
    printf '%s\n' '{"sessionId":"old-session","type":"message","message":{"role":"assistant","content":[{"type":"toolCall","name":"web_search"}]}}' >"$trace"
    printf '%s\n' '{"sessionId":"old-session","type":"message","message":{"role":"toolResult","toolName":"web_search","isError":false,"content":[{"type":"text","text":"https://docs.example.test/taskflow"}]}}' >>"$trace"
    ;;
  trajectory)
    trajectory="${trace%.jsonl}.trajectory.jsonl"
    : >"$trace"
    jq -nc '{sessionId:"test-session",type:"model.completed",data:{messagesSnapshot:[
      {role:"assistant",content:[{type:"toolCall",name:"web_fetch"}]},
      {role:"toolResult",toolName:"web_fetch",isError:false,content:[{type:"text",text:"https://docs.example.test/taskflow"}]}
    ]}}' >"$trajectory"
    ;;
  *)
    printf '%s\n' '{"sessionId":"test-session","type":"message","message":{"role":"assistant","content":[{"type":"toolCall","name":"web_search"}]}}' >"$trace"
    printf '%s\n' '{"sessionId":"test-session","type":"message","message":{"role":"toolResult","toolName":"web_search","isError":false,"content":[{"type":"text","text":"https://docs.example.test/taskflow"}]}}' >>"$trace"
    ;;
esac
jq -nc --arg trace "$trace" --arg packet "$packet" '{workspaceDir:"/tmp/research",skills:[{name:"source-grounded-research",eligible:true,modelVisible:true,blockedByAllowlist:false,blockedByAgentFilter:false}],result:{meta:{agentMeta:{model:"ollama/gpt-oss:20b",sessionId:"test-session",sessionFile:$trace,systemPromptReport:null}},payloads:[{text:$packet}]}}'
EOF
chmod +x "$fake"

run_blocked() {
  local scenario="$1" expected="$2"
  local out="$tmp/$scenario.out" err="$tmp/$scenario.err"
  if OPENCLAW_BIN="$fake" OPENCLAW_TEST_TRACE="$trace" OPENCLAW_RESEARCH_SCENARIO="$scenario" \
    bash "$root/verification/check-live-research-capability.sh" >"$out" 2>"$err"; then
    printf 'LIVE_RESEARCH_ADVERSARIAL_BLOCKED: %s incorrectly passed\n' "$scenario" >&2
    exit 2
  fi
  rg -q -- "$expected" "$err" || {
    printf 'LIVE_RESEARCH_ADVERSARIAL_BLOCKED: %s reason mismatch\n' "$scenario" >&2
    sed -n '1,20p' "$err" >&2
    exit 2
  }
}

run_blocked no-tool 'no current-session web tool call evidence'
run_blocked fake-source 'source URL lacks tool-result evidence'
run_blocked bad-claim 'evidence packet contract invalid'
run_blocked stale-trace 'no current-session web tool call evidence'

trajectory_out="$tmp/trajectory.out"
trajectory_err="$tmp/trajectory.err"
if ! OPENCLAW_BIN="$fake" OPENCLAW_TEST_TRACE="$trace" OPENCLAW_RESEARCH_SCENARIO=trajectory \
  bash "$root/verification/check-live-research-capability.sh" >"$trajectory_out" 2>"$trajectory_err"; then
  printf '%s\n' 'LIVE_RESEARCH_ADVERSARIAL_BLOCKED: trajectory fixture was rejected' >&2
  sed -n '1,20p' "$trajectory_err" >&2
  exit 2
fi
rg -q -- 'RESEARCH_CAPABILITY_PASS' "$trajectory_out" || {
  printf '%s\n' 'LIVE_RESEARCH_ADVERSARIAL_BLOCKED: trajectory fixture did not pass' >&2
  exit 2
}
printf '%s\n' 'LIVE_RESEARCH_ADVERSARIAL_TEST_PASS'
