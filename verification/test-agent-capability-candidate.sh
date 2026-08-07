#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
bash "$root/verification/validate-agent-capability-candidate.sh" "$root/config/agent-capability-candidate.json" >/dev/null || exit 2
jq -e '.prefixes["[research]"]=="research" and .prefixes["[code]"]=="coder" and .agents.research.model=="ollama/gpt-oss:20b" and .agents.coder.model=="ollama/qwen3-coder:30b"' "$root/config/agent-capability-candidate.json" >/dev/null || exit 2
printf '%s\n' 'AGENT_CAPABILITY_CANDIDATE_TEST_PASS'
