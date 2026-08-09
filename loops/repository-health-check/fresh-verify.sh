#!/usr/bin/env bash
set -u -o pipefail

if [[ $# -ne 1 ]]; then
  printf 'usage: %s <run-directory>\n' "$0" >&2
  exit 2
fi

run_dir="$1"
workspace_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$workspace_root/verification/openclaw-cli.sh"
verifier_workspace="${OPENCLAW_VERIFIER_WORKSPACE:-/home/ssssjiu/.openclaw/workspace-verifier}"
run_id="$(basename "$run_dir")"
packet="$workspace_root/loops/repository-health-check/VERIFICATION_PACKET.md"

[[ -d "$run_dir" && -f "$packet" ]] || { printf '%s\n' 'run directory or packet missing' >&2; exit 2; }

# The evaluator is sandboxed and read-only. Copy only the redacted packet and
# evidence files into its mounted workspace; never expose the builder workspace.
cp "$packet" "$verifier_workspace/VERIFICATION_PACKET.md"
cp "$run_dir"/*.txt "$verifier_workspace/" 2>/dev/null || true
cp "$run_dir/report.md" "$run_dir/checks.tsv" "$run_dir/result.env" "$verifier_workspace/"

raw="$run_dir/evaluator.raw.json"
result="$run_dir/evaluator-result.json"
session_key="agent:evaluator:repository-health-check-${run_id}"
session_key="${OPENCLAW_EVALUATOR_SESSION_KEY:-$session_key}"
bash "$workspace_root/verification/require-agent-graph.sh" "${OPENCLAW_GRAPH_ID:-}" "$session_key" || {
  printf '%s\n' 'BLOCKED_GRAPH_REQUIRED: evaluator graph binding missing or invalid' >&2
  exit 2
}

openclaw_cli agent --agent evaluator --session-key "$session_key" \
  --message 'You are a fresh-context read-only verifier. Do not edit, spawn, send, or mutate. Read /agent/VERIFICATION_PACKET.md and every evidence file named in it from /agent/. Return exactly one JSON object with taskId,status,checks,requiredFixes,summary. Do not return prose outside JSON.' \
  --json --timeout 180 > "$raw"

jq -e '.result.payloads[0].text' "$raw" >/dev/null || {
  printf '%s\n' 'evaluator response missing payload text' >&2
  exit 2
}
jq -r '.result.payloads[0].text' "$raw" > "$result"

jq -e '
  type == "object" and
  (.taskId | type == "string" and length > 0) and
  (.status | IN("PASS", "NEEDS_WORK", "BLOCKED_EVALUATION")) and
  (.checks | type == "array") and
  all(.checks[]; (.criterion|type == "string") and (.result|IN("pass","fail","unknown")) and (.evidence|type == "string")) and
  (.requiredFixes | type == "array") and
  (.summary | type == "string")
' "$result" >/dev/null || {
  printf '%s\n' 'evaluator result contract invalid' >&2
  exit 2
}

status="$(jq -r '.status' "$result")"
printf '%s\n' "taskId=repository-health-check" "status=$status" "evaluatorResult=$result"
case "$status" in
  PASS) exit 0 ;;
  NEEDS_WORK) exit 1 ;;
  BLOCKED_EVALUATION) exit 2 ;;
esac
