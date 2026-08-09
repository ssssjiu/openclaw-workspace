#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
failures=()
tmp="$(mktemp -d /tmp/openclaw-public-preflight.XXXXXX)"
trap 'rm -rf "$tmp"' EXIT
[[ -f "$root/config/runtime.example.json" ]] || failures+=("runtime-example-missing")
[[ -f "$root/contracts/runtime-config.schema.json" ]] || failures+=("runtime-schema-missing")
bash "$root/verification/validate-runtime-config.sh" "$root/config/runtime.example.json" >/dev/null 2>&1 && failures+=("example-config-must-not-validate")
bash "$root/distribution/build-public-package.sh" "$tmp/package" >/dev/null 2>&1 || failures+=("public-package-build-failed")
bash "$root/verification/public-secret-scan.sh" "$tmp/package" >/dev/null 2>&1 || failures+=("personal-values-remain-in-public-package")
if (cd "$tmp/package" && rg -n --hidden --glob '!**/public-release-preflight.sh' --glob '!**/test-public-package-clean-room.sh' --glob '!**/build-public-package.sh' --glob '!**/check-installed-hardening.sh' -- 'm3-demo|live-approval-e2e|test-live-approval' . >/dev/null 2>&1); then
  failures+=("verification-fixture-in-public-package")
fi
qa="$tmp/qa"
bash "$root/distribution/build-qa-package.sh" "$qa" >/dev/null 2>&1 || failures+=("qa-package-build-failed")
bash "$root/verification/public-secret-scan.sh" "$qa" >/dev/null 2>&1 || failures+=("qa-package-secret-scan-failed")
if (( ${#failures[@]} )); then
  printf '%s\n' 'PUBLIC_RELEASE_PREFLIGHT_BLOCKED'
  printf ' - %s\n' "${failures[@]}"
  exit 2
fi
printf '%s\n' 'PUBLIC_RELEASE_PREFLIGHT_PASS'
