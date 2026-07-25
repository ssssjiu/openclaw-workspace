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
  local name="$1" created="$2" expires="$3"
  if env -i PATH="$PATH" "${base_env[@]}" \
    LOBSTER_APPROVAL_CREATED_AT_MS="$created" \
    LOBSTER_APPROVAL_EXPIRES_AT_MS="$expires" \
    bash "$guard" "$fixture" >/dev/null 2>&1; then
    echo "STALE_APPROVAL_TEST_FAIL: $name"
    return 1
  fi
}

# Use values that are unambiguously stale, future-dated, or expired across
# runner clocks. This keeps the negative regression deterministic in CI.
expect_blocked stale 0 9999999999999 || exit 1
expect_blocked future 9999999999999 99999999999999 || exit 1
expect_blocked expired 1 2 || exit 1
expect_blocked missing '' '' || exit 1
echo 'STALE_APPROVAL_REGRESSION_PASS cases=3'
