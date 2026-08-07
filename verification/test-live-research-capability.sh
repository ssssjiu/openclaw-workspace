#!/usr/bin/env bash
set -u -o pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d /tmp/openclaw-research-capability-test.XXXXXX)"
trap 'gio trash "$tmp" >/dev/null 2>&1 || rm -rf -- "$tmp"' EXIT
fake="$tmp/openclaw"

cat >"$fake" <<'EOF'
#!/usr/bin/env bash
cat >"/tmp/openclaw-research-test-trace.jsonl" <<'TRACE'
{"sessionId":"test-session","type":"message","message":{"role":"assistant","content":[{"type":"toolCall","name":"web_search","arguments":{"query":"Task Flow"}}]}}
{"sessionId":"test-session","type":"message","message":{"role":"toolResult","toolName":"web_search","isError":false,"content":[{"type":"text","text":"https://docs.example.test/taskflow"}]}}
TRACE
cat <<JSON
{"workspaceDir":"/tmp/research","skills":[{"name":"source-grounded-research","eligible":true,"modelVisible":true,"blockedByAllowlist":false,"blockedByAgentFilter":false}],"result":{"meta":{"agentMeta":{"model":"ollama/gpt-oss:20b","sessionId":"test-session","sessionFile":"/tmp/openclaw-research-test-trace.jsonl","systemPromptReport":null}},"payloads":[{"text":"{\"classification\":\"TIME_SENSITIVE\",\"retrievedAt\":\"2026-07-28T00:00:00Z\",\"asOf\":\"2026-07-28\",\"sources\":[{\"url\":\"https://docs.example.test/taskflow\",\"claimIds\":[\"claim-1\"]}],\"claims\":[{\"id\":\"claim-1\",\"text\":\"fixture\",\"evidence\":[\"A supporting source excerpt.\"]}],\"uncertainties\":[]}"}]}}
JSON
EOF
chmod +x "$fake"
OPENCLAW_BIN="$fake" bash "$root/verification/check-live-research-capability.sh" >/dev/null || {
  printf '%s\n' 'LIVE_RESEARCH_CAPABILITY_TEST_BLOCKED' >&2
  exit 2
}
printf '%s\n' 'LIVE_RESEARCH_CAPABILITY_TEST_PASS'
