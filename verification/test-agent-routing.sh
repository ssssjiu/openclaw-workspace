#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d /tmp/openclaw-routing-test.XXXXXX)"
trap 'gio trash "$tmp" >/dev/null 2>&1 || rm -rf -- "$tmp"' EXIT

jq -n '{message:"What is the latest OpenClaw version?"}' > "$tmp/research.json"
jq -n '{message:"Refactor this Python code and run tests"}' > "$tmp/coding.json"
jq -n '{message:"Design a multi-agent approval architecture"}' > "$tmp/plan.json"
jq -n '{message:"Deploy the release and push it"}' > "$tmp/mutation.json"
jq -n '{message:"[research] Find the latest OpenClaw task-flow behavior"}' > "$tmp/explicit.json"

bash "$root/verification/select-agent-route.sh" "$tmp/research.json" > "$tmp/research.out" || exit 2
bash "$root/verification/select-agent-route.sh" "$tmp/coding.json" > "$tmp/coding.out" || exit 2
bash "$root/verification/select-agent-route.sh" "$tmp/plan.json" > "$tmp/plan.out" || exit 2
bash "$root/verification/select-agent-route.sh" "$tmp/mutation.json" > "$tmp/mutation.out" || exit 2
bash "$root/verification/select-agent-route.sh" "$tmp/explicit.json" > "$tmp/explicit.out" || exit 2

jq -e '(.routeId=="current-research" and .agent=="research" and .model=="ollama/qwen3.5:9b" and .approvalRequired==false)' "$tmp/research.out" >/dev/null || exit 2
jq -e '(.routeId=="coding" and .agent=="main" and .model=="ollama/qwen2.5-coder:14b")' "$tmp/coding.out" >/dev/null || exit 2
jq -e '(.routeId=="complex-planning" and .model=="ollama/gpt-oss:20b")' "$tmp/plan.out" >/dev/null || exit 2
jq -e '(.routeId=="mutation" and .agent=="orchestrator" and .approvalRequired==true)' "$tmp/mutation.out" >/dev/null || exit 2
jq -e '(.routeId=="current-research" and .method=="explicit-prefix" and .confidence=="high" and ((.reasons|index("user-explicit-prefix")) != null))' "$tmp/explicit.out" >/dev/null || exit 2
bash "$root/verification/run-routed-agent.sh" '[research] Find the latest OpenClaw task-flow behavior' --route-only > "$tmp/runner.out" || exit 2
jq -e '(.routeId=="current-research" and .agent=="research" and .approvalRequired==false)' "$tmp/runner.out" >/dev/null || exit 2
printf '%s\n' 'AGENT_ROUTING_TEST_PASS'
