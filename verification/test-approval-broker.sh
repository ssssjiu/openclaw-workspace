#!/usr/bin/env bash
set -u -o pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d /tmp/openclaw-approval-broker.XXXXXX)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/caps"
cap="$tmp/caps/capability.json"
request="$tmp/request.json"
target_hash="$(printf '%s' approved-scope | sha256sum | awk '{print $1}')"
jq -n --arg runDir "$tmp/run" --arg targetHash "$target_hash" '{operation:"git-commit",runDir:$runDir,flowId:"flow-fixture",revision:1,approvalId:"approval-fixture",approver:"discord:334304017289314307",targetHash:$targetHash,criteriaHash:("b"*64),workflowHash:("c"*64),evidenceHash:("d"*64)}' > "$request"

if OPENCLAW_APPROVAL_CAPABILITY_ROOT="$tmp/caps" bash "$root/verification/approval-broker.sh" issue "$cap" "$request" >/dev/null 2>&1; then
  printf '%s\n' 'APPROVAL_BROKER_REGRESSION_FAIL: issuer was not blocked' >&2
  exit 1
fi
OPENCLAW_APPROVAL_CAPABILITY_ROOT="$tmp/caps" OPENCLAW_APPROVAL_BROKER_ISSUER=gateway bash "$root/verification/approval-broker.sh" issue "$cap" "$request" >/dev/null || exit 1
if OPENCLAW_APPROVAL_CAPABILITY_ROOT="$tmp/caps" OPENCLAW_APPROVAL_BROKER_ISSUER=gateway bash "$root/verification/approval-broker.sh" issue "$cap" "$request" >/dev/null 2>&1; then
  printf '%s\n' 'APPROVAL_BROKER_REGRESSION_FAIL: existing capability was overwritten' >&2
  exit 1
fi
OPENCLAW_APPROVAL_CAPABILITY_ROOT="$tmp/caps" bash "$root/verification/approval-broker.sh" verify "$cap" git-commit "$tmp/run" >/dev/null || exit 1
jq '.operation="git-push"' "$cap" > "$tmp/tampered.json"
if OPENCLAW_APPROVAL_CAPABILITY_ROOT="$tmp/caps" bash "$root/verification/approval-broker.sh" verify "$tmp/tampered.json" git-commit "$tmp/run" >/dev/null 2>&1; then
  printf '%s\n' 'APPROVAL_BROKER_REGRESSION_FAIL: tampered capability passed' >&2
  exit 1
fi
OPENCLAW_APPROVAL_CAPABILITY_ROOT="$tmp/caps" bash "$root/verification/approval-broker.sh" consume "$cap" git-commit "$tmp/run" >/dev/null || exit 1
if OPENCLAW_APPROVAL_CAPABILITY_ROOT="$tmp/caps" bash "$root/verification/approval-broker.sh" verify "$cap" git-commit "$tmp/run" >/dev/null 2>&1; then
  printf '%s\n' 'APPROVAL_BROKER_REGRESSION_FAIL: consumed capability reused' >&2
  exit 1
fi
cap2="$tmp/caps/capability-race.json"
OPENCLAW_APPROVAL_CAPABILITY_ROOT="$tmp/caps" OPENCLAW_APPROVAL_BROKER_ISSUER=gateway bash "$root/verification/approval-broker.sh" issue "$cap2" "$request" >/dev/null || exit 1
out1="$tmp/consume-1.out"; out2="$tmp/consume-2.out"
OPENCLAW_APPROVAL_CAPABILITY_ROOT="$tmp/caps" bash "$root/verification/approval-broker.sh" consume "$cap2" git-commit "$tmp/run" >"$out1" 2>&1 & p1=$!
OPENCLAW_APPROVAL_CAPABILITY_ROOT="$tmp/caps" bash "$root/verification/approval-broker.sh" consume "$cap2" git-commit "$tmp/run" >"$out2" 2>&1 & p2=$!
s1=0; s2=0; wait "$p1" || s1=$?; wait "$p2" || s2=$?
if [[ "$s1" -eq 0 && "$s2" -eq 0 ]] || [[ "$s1" -ne 0 && "$s2" -ne 0 ]]; then
  printf '%s\n' 'APPROVAL_BROKER_REGRESSION_FAIL: concurrent consume did not have exactly one winner' >&2
  exit 1
fi
printf '%s\n' 'APPROVAL_BROKER_REGRESSION_PASS'
