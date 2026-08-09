#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
output="$(mktemp /tmp/openclaw-shadow-test.XXXXXX)"
trap 'gio trash "$output" >/dev/null 2>&1 || rm -f -- "$output"' EXIT
if bash "$root/verification/run-shadow-promotion.sh" > "$output"; then
  printf 'SHADOW_TEST_BLOCKED: missing live approval was accepted\n' >&2
  exit 2
fi
jq -e '.mode=="shadow" and .automaticMutation==false and .externalEffects==[] and .levels.M2=="BLOCKED" and .levels.M3=="BLOCKED" and any(.checks[]; .id=="approval-identity" and .status=="UNKNOWN")' "$output" >/dev/null || { printf 'SHADOW_TEST_BLOCKED: shadow contract invalid\n' >&2; exit 2; }
printf 'SHADOW_PROMOTION_TEST_PASS\n'
