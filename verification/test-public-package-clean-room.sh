#!/usr/bin/env bash
set -u -o pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d /tmp/openclaw-public-clean-room.XXXXXX)"
trap 'rm -rf "$tmp"' EXIT

bash "$root/distribution/build-public-package.sh" "$tmp/package" >/dev/null || {
  printf '%s\n' 'PUBLIC_CLEAN_ROOM_BLOCKED: package build failed' >&2
  exit 2
}
bash "$root/verification/public-secret-scan.sh" "$tmp/package" >/dev/null || {
  printf '%s\n' 'PUBLIC_CLEAN_ROOM_BLOCKED: secret scan failed' >&2
  exit 2
}
for required in verification/mutation-gate.sh verification/target-hash.sh verification/approval-broker.sh verification/approval-broker-daemon.py contracts/validate-approval-identity.sh; do
  [[ -f "$tmp/package/$required" ]] || {
    printf 'PUBLIC_CLEAN_ROOM_BLOCKED: missing %s\n' "$required" >&2
    exit 2
  }
done
if (cd "$tmp/package" && rg -n --hidden --glob '!**/test-public-package-clean-room.sh' --glob '!**/public-release-preflight.sh' --glob '!**/build-public-package.sh' --glob '!**/check-installed-hardening.sh' -- 'discord:[0-9]{15,}|/home/[^/]+/\.openclaw/workspace|l3-demo|live-approval-e2e|test-live-approval' . >/dev/null 2>&1); then
  printf '%s\n' 'PUBLIC_CLEAN_ROOM_BLOCKED: private runtime value leaked' >&2
  exit 2
fi
printf '%s\n' 'PUBLIC_CLEAN_ROOM_PASS'
