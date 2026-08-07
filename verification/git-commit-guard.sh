#!/usr/bin/env bash
set -u -o pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
run_dir="${OPENCLAW_APPROVAL_RUN_DIR:-}"
flow_id="${OPENCLAW_APPROVAL_FLOW_ID:-}"
[[ -n "$run_dir" && -n "$flow_id" ]] || {
  printf '%s\n' 'BLOCKED_COMMIT_GATE: approved run directory and flow are required' >&2
  exit 2
}
bash "$root/verification/mutation-gate.sh" "$run_dir" "$root/loops/git-commit/criteria.json" git-commit >/dev/null || exit $?
expected="$(jq -r '.stagedDiffSha256 // empty' "$run_dir/preflight.json")"
actual="$(git diff --cached --binary | sha256sum | awk '{print $1}')"
[[ -n "$expected" && "$actual" == "$expected" ]] || {
  printf '%s\n' 'BLOCKED_COMMIT_GATE: staged diff does not match approved preflight' >&2
  exit 2
}
bash "$root/verification/approval-broker.sh" consume "${OPENCLAW_APPROVAL_CAPABILITY_FILE:-}" git-commit "$run_dir" >/dev/null || exit $?
printf '%s\n' 'COMMIT_GATE_PASS'
