#!/usr/bin/env bash
set -u -o pipefail

adapter_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
files=(
  adapter.json
  m3-criteria.json
  repository-file-change.lobster
  preflight.sh
  apply.sh
  canary.sh
  verify.sh
  rollback.sh
  fresh-verify.sh
  collect-observability.sh
  implementation-hash.sh
)

for file in "${files[@]}"; do
  [[ -f "$adapter_dir/$file" ]] || { printf 'MISSING:%s\n' "$file" >&2; exit 2; }
  sha256sum "$adapter_dir/$file"
done | sort -k2 | sha256sum | awk '{print $1}'
