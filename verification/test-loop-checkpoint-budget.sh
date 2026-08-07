#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
run="$root/loops/.checkpoint-budget-fixture-$$"
trap 'gio trash "$run" >/dev/null 2>&1 || rm -rf -- "$run"' EXIT
mkdir -p "$run"
bash "$root/loops/state.sh" init "$run" checkpoint-fixture fixture 60 10 2 flow-fixture 1000 2 >/dev/null || exit 2
bash "$root/loops/state.sh" checkpoint "$run" EXECUTING worker 1 0 10 ERR_SAME >/dev/null || exit 2
bash "$root/loops/state.sh" checkpoint "$run" RETRY retry 2 1 20 ERR_SAME >/dev/null || exit 2
[[ "$(jq -r .sameErrorCount "$run/state.json")" == 2 ]] || { printf 'LOOP_CHECKPOINT_TEST_BLOCKED: repeated error count not persisted\n' >&2; exit 2; }
if bash "$root/loops/state.sh" checkpoint "$run" RETRY retry 3 2 30 ERR_SAME >/dev/null 2>&1; then
  printf 'LOOP_CHECKPOINT_TEST_BLOCKED: repeated error budget bypassed\n' >&2
  exit 2
fi
printf 'LOOP_CHECKPOINT_BUDGET_TEST_PASS\n'
