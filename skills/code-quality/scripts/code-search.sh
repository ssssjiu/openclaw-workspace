#!/usr/bin/env bash
set -euo pipefail

usage() {
  echo "usage: $0 ROOT QUERY [--files]" >&2
  exit 2
}

[[ $# -ge 2 ]] || usage
root=$1
query=$2
mode=${3:-}
[[ -d "$root" ]] || { echo "not a directory: $root" >&2; exit 2; }
command -v rg >/dev/null || { echo "rg is required" >&2; exit 127; }

if [[ "$mode" == "--files" ]]; then
  rg --files "$root" \
    -g '!node_modules' -g '!vendor' -g '!dist' -g '!build' \
    -g '!coverage' -g '!test-results' -g '!playwright-report' |
    rg --fixed-strings "$query"
else
  rg --line-number --column --smart-case --hidden \
    -g '!.git' -g '!node_modules' -g '!vendor' -g '!dist' -g '!build' \
    -g '!coverage' -g '!test-results' -g '!playwright-report' \
    -- "$query" "$root"
fi
