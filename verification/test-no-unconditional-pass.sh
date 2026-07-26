#!/usr/bin/env bash
set -u -o pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d /tmp/openclaw-no-unconditional-pass.XXXXXX)"
trap 'rm -rf "$tmp"' EXIT

fake_bin="$tmp/bin"
mkdir -p "$fake_bin"
cat > "$fake_bin/openclaw" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF
chmod +x "$fake_bin/openclaw"

if PATH="$fake_bin:$PATH" bash "$root/verification/taskflow-scenario-baseline.sh" "$tmp/baseline" >/dev/null 2>&1; then
  printf '%s\n' 'UNCONDITIONAL_PASS_REGRESSION_FAIL: baseline failure returned success' >&2
  exit 1
fi
jq -e '.readOnlyChecks[0].status == "BLOCKED"' "$tmp/baseline/scenario-evidence.json" >/dev/null || {
  printf '%s\n' 'UNCONDITIONAL_PASS_REGRESSION_FAIL: baseline did not record BLOCKED' >&2
  exit 1
}

if OPENCLAW_LOBSTER_ROOT="$tmp/empty" bash "$root/verification/check-approval-bridge.sh" >/dev/null 2>&1; then
  printf '%s\n' 'UNCONDITIONAL_PASS_REGRESSION_FAIL: deferred bridge check returned success' >&2
  exit 1
fi

printf '%s\n' 'UNCONDITIONAL_PASS_REGRESSION_PASS'
