#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
output="$(mktemp /tmp/openclaw-harness-audit.XXXXXX)"
trap 'rm -f "$output"' EXIT
bash "$root/verification/run-harness-loop-audit.sh" > "$output" || exit 2
jq -e '.schemaVersion==1 and .automaticMutation==false and .externalEffects==[] and (.checks|length)>=6 and .status=="PASS"' "$output" >/dev/null || {
  printf '%s\n' 'HARNESS_LOOP_AUDIT_TEST_BLOCKED' >&2
  cat "$output" >&2
  exit 2
}
printf '%s\n' 'HARNESS_LOOP_AUDIT_TEST_PASS'
