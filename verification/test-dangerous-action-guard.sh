#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
for action in commit push pr deploy delete credential restart mutation; do
  if bash "$root/verification/dangerous-action-guard.sh" "$action" >/dev/null 2>&1; then printf 'DANGEROUS_ACTION_TEST_BLOCKED: %s accepted without approval\n' "$action" >&2; exit 2; fi
done
bash "$root/verification/dangerous-action-guard.sh" report | rg -q '^DANGEROUS_ACTION_CLEAR' || exit 2
printf '%s\n' 'DANGEROUS_ACTION_REGRESSION_PASS'
