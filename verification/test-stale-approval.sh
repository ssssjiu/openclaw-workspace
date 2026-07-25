#!/usr/bin/env bash
set -u -o pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
guard="$root/loops/pull-request/assert-approval-identity.sh"
fixture="$root/loops/pull-request/runs/20260725T093512Z"
[[ -f "$fixture/preflight.json" ]] || { echo 'STALE_APPROVAL_TEST_BLOCKED: fixture missing' >&2; exit 2; }

base_env=(
  LOBSTER_APPROVAL_APPROVED_BY='Chat approval (discord:334304017289314307)'
  LOBSTER_APPROVAL_ID='test-approval'
  LOBSTER_APPROVAL_FLOW_ID='test-flow'
)
expect_blocked() {
  if env "${base_env[@]}" "$@" "$guard" "$fixture" >/dev/null 2>&1; then
    echo "STALE_APPROVAL_TEST_FAIL: $1"
    return 1
  fi
}

now_ms="$(( $(date +%s) * 1000 ))"
old_ms="$(( now_ms - 600000 ))"
future_expiry="$(( now_ms + 600000 ))"
expect_blocked env LOBSTER_APPROVAL_CREATED_AT_MS="$old_ms" LOBSTER_APPROVAL_EXPIRES_AT_MS="$future_expiry" || exit 1
expect_blocked env LOBSTER_APPROVAL_CREATED_AT_MS="$(( now_ms + 600000 ))" LOBSTER_APPROVAL_EXPIRES_AT_MS="$future_expiry" || exit 1
expect_blocked env LOBSTER_APPROVAL_CREATED_AT_MS="$(( now_ms - 1000 ))" LOBSTER_APPROVAL_EXPIRES_AT_MS="$(( now_ms - 1 ))" || exit 1
echo 'STALE_APPROVAL_REGRESSION_PASS cases=3'
