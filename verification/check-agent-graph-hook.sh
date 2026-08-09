#!/usr/bin/env bash
set -u -o pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
plugin="$root/plugins/agent-graph-policy"
config="${OPENCLAW_CONFIG_PATH:-$HOME/.openclaw/openclaw.json}"
fail() { printf 'AGENT_GRAPH_HOOK_BLOCKED: %s\n' "$1" >&2; exit 2; }

[[ -f "$plugin/openclaw.plugin.json" && -f "$plugin/package.json" && -f "$plugin/index.js" ]] || fail 'plugin files missing'
rg -q --fixed-strings 'api.on("before_agent_run"' "$plugin/index.js" || fail 'before_agent_run hook missing'
rg -q --fixed-strings 'ctx?.trigger !== "subagent"' "$plugin/index.js" || fail 'subagent scope guard missing'
rg -q --fixed-strings 'BLOCKED_GRAPH_REQUIRED' "$plugin/index.js" || fail 'fail-closed block missing'
rg -q --fixed-strings 'agent-orchestrator' "$plugin/index.js" || fail 'existing graph runner marker missing'
rg -q --fixed-strings 'registryAllows' "$plugin/index.js" || fail 'durable registry binding missing'
rg -q --fixed-strings 'ACTIVE' "$plugin/index.js" || fail 'active registry check missing'
rg -q --fixed-strings 'sessionPrefixes' "$plugin/index.js" || fail 'session prefix binding missing'
rg -q --fixed-strings 'graph-registry.sh' "$root/verification/run-agent-orchestrator-smoke.sh" || fail 'graph runner registry acquisition missing'
rg -q --fixed-strings 'require-agent-graph.sh' "$root/loops/m3-demo/fresh-verify.sh" || fail 'M3 evaluator graph gate missing'
rg -q --fixed-strings 'require-agent-graph.sh' "$root/loops/repository-file-change/fresh-verify.sh" || fail 'repository evaluator graph gate missing'
rg -q --fixed-strings 'require-agent-graph.sh' "$root/loops/git-commit/fresh-verify.sh" || fail 'git evaluator graph gate missing'
rg -q --fixed-strings 'require-agent-graph.sh' "$root/loops/m3-demo/preflight.sh" || fail 'M3 preflight graph gate missing'
rg -q --fixed-strings 'require-agent-graph.sh' "$root/loops/repository-file-change/preflight.sh" || fail 'repository preflight graph gate missing'
rg -q --fixed-strings 'require-agent-graph.sh' "$root/loops/git-commit/preflight.sh" || fail 'git preflight graph gate missing'
rg -q --fixed-strings 'require-agent-graph.sh' "$root/loops/git-push/preflight.sh" || fail 'git-push preflight graph gate missing'
rg -q --fixed-strings 'require-agent-graph.sh' "$root/loops/repository-health-check/run.sh" || fail 'health-check graph gate missing'
rg -q --fixed-strings 'agent-graph-policy' "$config" || fail 'plugin not configured'
jq -e '.plugins.entries["agent-graph-policy"].enabled == true and .plugins.entries["agent-graph-policy"].hooks.allowConversationAccess == true' "$config" >/dev/null 2>&1 || fail 'hook runtime permission not enabled'

printf 'AGENT_GRAPH_HOOK_INTACT\n'
