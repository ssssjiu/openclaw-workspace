#!/usr/bin/env bash
set -u -o pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d /tmp/openclaw-mutation-gate.XXXXXX)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/run"
jq -n '{status:"PREFLIGHT_PASS",adapter:"git-commit"}' > "$tmp/run/preflight.json"
jq -n '{requiredApprover:"discord:334304017289314307"}' > "$tmp/criteria.json"

if OPENCLAW_APPROVAL_GATE= bash "$root/verification/mutation-gate.sh" "$tmp/run" "$tmp/criteria.json" git-commit >/dev/null 2>&1; then
  printf '%s\n' 'MUTATION_GATE_REGRESSION_FAIL: incomplete approval passed' >&2
  exit 1
fi

if OPENCLAW_APPROVAL_GATE=GATEWAY_VERIFIED bash "$root/verification/mutation-gate.sh" "$tmp/run" "$tmp/criteria.json" git-commit >/dev/null 2>&1; then
  printf '%s\n' 'MUTATION_GATE_REGRESSION_FAIL: missing identity passed' >&2
  exit 1
fi

printf '%s\n' 'MUTATION_GATE_REGRESSION_PASS'
