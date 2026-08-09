#!/usr/bin/env bash
set -u -o pipefail

workspace_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$workspace_root/verification/openclaw-cli.sh"
# run_check below runs commands under `timeout`, which execve's argv[0] and
# can't see shell functions -- resolve the actual openclaw invocation into an
# array once instead of calling the openclaw_cli function under timeout.
if [[ -n "${OPENCLAW_BIN:-}" ]]; then
  openclaw_argv=("$OPENCLAW_BIN")
elif command -v openclaw >/dev/null 2>&1; then
  openclaw_argv=(openclaw)
else
  openclaw_argv=(/usr/bin/node /opt/openclaw-runtime/openclaw/dist/index.js)
fi
"$workspace_root/verification/require-agent-graph.sh" "${OPENCLAW_GRAPH_ID:-}" "${OPENCLAW_EVALUATOR_SESSION_KEY:-}" >/dev/null || exit 2
max_total_seconds="${HEALTH_CHECK_MAX_TOTAL_SECONDS:-120}"
max_check_seconds="${HEALTH_CHECK_MAX_CHECK_SECONDS:-20}"
if [[ -f "$workspace_root/loops/STOP" ]]; then
  printf '%s\n' 'status=BLOCKED' 'reason=loops/STOP exists' >&2
  exit 2
fi
started_epoch="$(date +%s)"
run_id="$(date -u +%Y%m%dT%H%M%SZ)"
run_dir="$workspace_root/loops/repository-health-check/runs/$run_id"
mkdir -p "$run_dir"

overall="PASS"
errors=0
warnings=0

record() {
  local name="$1" status="$2" evidence="$3"
  printf '%s\t%s\t%s\n' "$name" "$status" "$evidence" >> "$run_dir/checks.tsv"
  if [[ "$status" == "FAIL" ]]; then
    errors=$((errors + 1)); overall="NEEDS_WORK"
  elif [[ "$status" == "WARN" ]]; then
    warnings=$((warnings + 1)); [[ "$overall" == "PASS" ]] && overall="NEEDS_WORK"
  fi
}

run_check() {
  local name="$1"; shift
  local output="$run_dir/${name//[^a-zA-Z0-9_-]/_}.txt"
  local elapsed=$(( $(date +%s) - started_epoch ))
  if (( elapsed >= max_total_seconds )); then
    printf '%s\n' "total execution budget exceeded before $name" > "$output"
    record "$name" FAIL "$output"
    return
  fi
  if timeout --kill-after=2s "${max_check_seconds}s" "$@" >"$output" 2>&1; then
    record "$name" PASS "$output"
  else
    record "$name" FAIL "$output"
  fi
}

printf '%s\n' 'name	status	evidence' > "$run_dir/checks.tsv"
git -C "$workspace_root" status --short > "$run_dir/workspace-git-before.txt" 2>&1 || true

if openclaw_cli_available; then
  run_check config-validate "${openclaw_argv[@]}" config validate
  run_check agents-list "${openclaw_argv[@]}" agents list --json
  run_check hooks-list "${openclaw_argv[@]}" hooks list --json
  run_check task-audit "${openclaw_argv[@]}" tasks audit --json
  run_check task-flow-list "${openclaw_argv[@]}" tasks flow list --json
  run_check gateway-status "${openclaw_argv[@]}" gateway status --require-rpc
else
  printf '%s\n' 'openclaw CLI not found' > "$run_dir/openclaw-missing.txt"
  record openclaw-cli FAIL "$run_dir/openclaw-missing.txt"
fi

if git -C "$workspace_root" status --short > "$run_dir/workspace-git-after.txt" 2>&1; then
  cp "$run_dir/workspace-git-after.txt" "$run_dir/workspace-git-status.txt"
  record workspace-git-status PASS "$run_dir/workspace-git-status.txt"
else
  cp "$run_dir/workspace-git-after.txt" "$run_dir/workspace-git-status.txt"
  record workspace-git-status FAIL "$run_dir/workspace-git-status.txt"
fi

grep -v "loops/repository-health-check/runs/$run_id" "$run_dir/workspace-git-before.txt" > "$run_dir/workspace-git-before.normalized" || true
grep -v "loops/repository-health-check/runs/$run_id" "$run_dir/workspace-git-after.txt" > "$run_dir/workspace-git-after.normalized" || true
if cmp -s "$run_dir/workspace-git-before.normalized" "$run_dir/workspace-git-after.normalized"; then
  printf '%s\n' 'No project Git status change outside this run evidence directory.' > "$run_dir/workspace-mutation-check.txt"
  record workspace-mutation-check PASS "$run_dir/workspace-mutation-check.txt"
else
  printf '%s\n' 'Project Git status changed during the run.' > "$run_dir/workspace-mutation-check.txt"
  diff -u "$run_dir/workspace-git-before.normalized" "$run_dir/workspace-git-after.normalized" >> "$run_dir/workspace-mutation-check.txt" || true
  record workspace-mutation-check FAIL "$run_dir/workspace-mutation-check.txt"
fi

# Gateway unavailability is a runtime warning for this read-only report.
if grep -q $'gateway-status\tFAIL\t' "$run_dir/checks.tsv"; then
  sed -i 's/^gateway-status\tFAIL\t/gateway-status\tWARN\t/' "$run_dir/checks.tsv"
  errors=$((errors - 1)); warnings=$((warnings + 1)); overall="NEEDS_WORK"
fi

cat > "$run_dir/report.md" <<EOF
# Repository Health Check

- Run ID: $run_id
- Status: $overall
- Errors: $errors
- Warnings: $warnings
- Max total seconds: $max_total_seconds
- Max seconds per check: $max_check_seconds

## Checks

See [checks.tsv](./checks.tsv) and the linked output files.

This run is report-only. It performed no mutation, delivery, installation,
restart, deployment, or external message send.
EOF

printf '%s\n' "status=$overall" > "$run_dir/result.env"
printf '%s\n' "runId=$run_id" >> "$run_dir/result.env"
printf '%s\n' "report=$run_dir/report.md" >> "$run_dir/result.env"

printf '%s\n' "status=$overall"
printf '%s\n' "runId=$run_id"
printf '%s\n' "report=$run_dir/report.md"
