#!/usr/bin/env bash
set -u -o pipefail

adapter_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
files=(
  criteria.json
  m3-demo.lobster
  common.sh
  preflight.sh
  canary.sh
  apply.sh
  verify.sh
  rollback.sh
  fresh-verify.sh
  assert-approval-identity.sh
  collect-observability.sh
  promotion-check.sh
  implementation-hash.sh
)

for file in "${files[@]}"; do
  [[ -f "$adapter_dir/$file" ]] || { printf 'MISSING:%s\n' "$file" >&2; exit 2; }
  sha256sum "$adapter_dir/$file"
done | sort -k2 | sha256sum | awk '{print $1}'
