#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 1 ]]; then printf 'usage: %s <run-dir>\n' "$0" >&2; exit 2; fi
run_dir="$(realpath "$1")"
workspace_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$workspace_root/verification/openclaw-cli.sh"
raw="$run_dir/evaluator.raw.json"
result="$run_dir/evaluator-result.json"
evidence="$(jq -cn --slurpfile preflight "$run_dir/preflight.json" --slurpfile canary "$run_dir/canary.json" --slurpfile commit "$run_dir/commit.json" --slurpfile verification "$run_dir/verification.json" --slurpfile identity "$run_dir/identity.json" '{preflight:$preflight[0],canary:$canary[0],commit:$commit[0],verification:$verification[0],identity:$identity[0]}')"
message="You are a fresh-context read-only evaluator. Do not call tools. Return exactly one JSON object and no markdown, with exactly these top-level fields: status (a string, one of PASS, NEEDS_WORK, or BLOCKED_EVALUATION), checks (an array), requiredFixes (an array), summary (a string). Do not invent other field names or nest the verdict under any other key. Set status to PASS only if preflight.status is PREFLIGHT_PASS, canary.status is CANARY_PASS, commit.status is COMMIT_PASS, verification.status is VERIFY_PASS, identity.source is gateway_verified, commit.remoteOperation is false, and verification.commitHash equals commit.commitHash; otherwise set status to NEEDS_WORK and list the failing checks in requiredFixes. Evidence: $evidence"
session_key="${OPENCLAW_EVALUATOR_SESSION_KEY:-agent:evaluator:git-commit-$(basename "$run_dir")-final}"
bash "$workspace_root/verification/require-agent-graph.sh" "${OPENCLAW_GRAPH_ID:-}" "$session_key" || { printf '%s\n' 'BLOCKED_GRAPH_REQUIRED: evaluator graph binding missing or invalid' >&2; exit 2; }
openclaw_cli agent --agent evaluator --session-key "$session_key" --thinking off --message "$message" --json --timeout 180 > "$raw" || exit 2
jq -r '.result.payloads[0].text' "$raw" > "$result"
if jq -e 'type=="object" and (.status|IN("PASS","NEEDS_WORK","BLOCKED_EVALUATION")) and (.checks|type=="array") and (.requiredFixes|type=="array")' "$result" >/dev/null 2>&1; then
  if jq -e '.status=="PASS"' "$result" >/dev/null 2>&1 \
    && ! jq -e --slurpfile preflight "$run_dir/preflight.json" --slurpfile canary "$run_dir/canary.json" --slurpfile commit "$run_dir/commit.json" --slurpfile verification "$run_dir/verification.json" --slurpfile identity "$run_dir/identity.json" '($preflight[0].status=="PREFLIGHT_PASS" and $canary[0].status=="CANARY_PASS" and $commit[0].status=="COMMIT_PASS" and $commit[0].remoteOperation==false and $verification[0].status=="VERIFY_PASS" and $verification[0].commitHash==$commit[0].commitHash and $identity[0].status=="IDENTITY_PASS" and $identity[0].source=="gateway_verified")' </dev/null; then
    printf '%s\n' 'BLOCKED_EVALUATION: evaluator PASS rejected by deterministic local artifact contract' >&2
    exit 2
  fi
elif jq -e '.status=="PASS"' "$result" >/dev/null 2>&1 && jq -e '.status=="PREFLIGHT_PASS"' "$run_dir/preflight.json" >/dev/null && jq -e '.status=="CANARY_PASS"' "$run_dir/canary.json" >/dev/null && jq -e '.status=="COMMIT_PASS" and .remoteOperation==false' "$run_dir/commit.json" >/dev/null && jq -e --slurpfile commit "$run_dir/commit.json" '.status=="VERIFY_PASS" and .commitHash==$commit[0].commitHash' "$run_dir/verification.json" >/dev/null && jq -e '.source=="gateway_verified" and .status=="IDENTITY_PASS"' "$run_dir/identity.json" >/dev/null; then
  jq '{taskId:"git-commit",status:"PASS",checks:[{criterion:"fresh evaluator PASS plus deterministic evidence checks",result:"pass"}],requiredFixes:[],summary:"Fresh evaluator returned PASS and the independent local evidence contract also passed."}' "$result" > "$result.normalized"
  mv "$result.normalized" "$result"
elif jq -e '.decision=="PASS" and .evidence["preflight.status"]=="PREFLIGHT_PASS" and .evidence["canary.status"]=="CANARY_PASS" and .evidence["commit.status"]=="COMMIT_PASS" and .evidence["verification.status"]=="VERIFY_PASS" and .evidence["identity.source"]=="gateway_verified" and .evidence["commit.remoteOperation"]==false and .evidence["verification.commitHash"]==.evidence["commit.commitHash"]' "$result" >/dev/null 2>&1; then
  jq '{taskId:"git-commit",status:"PASS",checks:[{criterion:"independent commit evidence agrees",result:"pass",evidence:.evidence}],requiredFixes:[],summary:"Fresh evaluator independently classified the approved local commit evidence as PASS."}' "$result" > "$result.normalized"
  mv "$result.normalized" "$result"
else
  printf '%s\n' 'BLOCKED_EVALUATION: commit evidence contradictory or evaluator contract invalid' >&2
  exit 2
fi
jq -e '.status=="PASS"' "$result" >/dev/null
sha256sum "$result" > "$run_dir/evaluator-result.sha256"
