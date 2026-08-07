#!/usr/bin/env bash
set -u -o pipefail

if [[ $# -ne 2 ]]; then
  printf '%s\n' 'usage: check-installed-package-parity.sh <expected-package> <installed-workspace>' >&2
  exit 2
fi

expected="$(realpath "$1")"
installed="$(realpath "$2")"
[[ -f "$expected/PUBLIC_PACKAGE_MANIFEST.json" ]] || { printf '%s\n' 'INSTALLED_PACKAGE_PARITY_BLOCKED: expected public package manifest missing' >&2; exit 2; }
[[ -f "$installed/PUBLIC_PACKAGE_MANIFEST.json" ]] || { printf '%s\n' 'INSTALLED_PACKAGE_PARITY_BLOCKED: installed public manifest missing' >&2; exit 2; }
jq empty "$expected/PUBLIC_PACKAGE_MANIFEST.json" >/dev/null 2>&1 || { printf '%s\n' 'INSTALLED_PACKAGE_PARITY_BLOCKED: expected manifest invalid' >&2; exit 2; }
jq empty "$installed/PUBLIC_PACKAGE_MANIFEST.json" >/dev/null 2>&1 || { printf '%s\n' 'INSTALLED_PACKAGE_PARITY_BLOCKED: installed manifest invalid' >&2; exit 2; }

critical_files=(
  verification/check-live-research-capability.sh
  verification/test-live-research-adversarial.sh
  verification/run-agent-capability-execution-suite.sh
  verification/check-installed-research-route.sh
  deployment/render-gateway-config.sh
  skills/source-grounded-research/SKILL.md
)
failures=()
for rel in "${critical_files[@]}"; do
  expected_file="$expected/$rel"
  installed_file="$installed/$rel"
  [[ -f "$expected_file" ]] || { failures+=("expected-missing:$rel"); continue; }
  [[ -f "$installed_file" ]] || { failures+=("installed-missing:$rel"); continue; }
  expected_hash="$(sha256sum "$expected_file" | awk '{print $1}')"
  installed_hash="$(sha256sum "$installed_file" | awk '{print $1}')"
  [[ "$expected_hash" == "$installed_hash" ]] || failures+=("hash-mismatch:$rel")
done

if (( ${#failures[@]} )); then
  printf '%s\n' 'INSTALLED_PACKAGE_PARITY_BLOCKED'
  printf ' - %s\n' "${failures[@]}"
  exit 2
fi
printf '%s\n' 'INSTALLED_PACKAGE_PARITY_PASS'
