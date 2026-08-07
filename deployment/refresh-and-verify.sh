#!/usr/bin/env bash
set -u -o pipefail

if [[ $# -ne 2 ]]; then
  printf '%s\n' 'usage: refresh-and-verify.sh <runtime-source> <source-config>' >&2
  exit 2
fi

script_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
runtime_source="$(realpath "$1")"
source_config="$(realpath "$2")"
package_parent="$(mktemp -d /tmp/openclaw-refresh-verify.XXXXXX)"
package="$package_parent/package"

printf 'REFRESH_VERIFY_PACKAGE=%s\n' "$package"
bash "$script_root/distribution/build-public-package.sh" "$package" || exit $?
bash "$script_root/verification/public-secret-scan.sh" "$package" || exit $?
bash "$script_root/verification/test-public-package-clean-room.sh" "$package" || exit $?
bash "$script_root/verification/public-release-preflight.sh" "$package" || exit $?

sudo bash "$script_root/deployment/activate-privileged-runtime.sh" \
  "$package" "$runtime_source" "$source_config" || exit $?

bash "$script_root/verification/check-installed-package-parity.sh" \
  "$package" /opt/openclaw-workspace || exit $?
bash "$script_root/verification/check-installed-research-route.sh" \
  /etc/openclaw/openclaw.json || exit $?
sudo -u openclaw-gateway env \
  HOME=/var/lib/openclaw-gateway \
  OPENCLAW_CONFIG_PATH=/etc/openclaw/openclaw.json \
  OPENCLAW_STATE_DIR=/var/lib/openclaw-gateway \
  OPENCLAW_WORKSPACE_ROOT=/opt/openclaw-workspace \
  OPENCLAW_RUNTIME_CONFIG=/etc/openclaw/runtime.json \
  OPENCLAW_BROKER_SOCKET=/run/openclaw-broker/broker.sock \
  OPENCLAW_APPROVAL_EVIDENCE_DIR=/var/lib/openclaw-gateway/approval-evidence \
  PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
  bash /opt/openclaw-workspace/verification/check-live-research-capability.sh || exit $?

printf '%s\n' 'REFRESH_AND_VERIFY_PASS'
