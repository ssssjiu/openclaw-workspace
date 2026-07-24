#!/usr/bin/env bash
set -euo pipefail

[[ $# -eq 1 ]] || { echo "usage: $0 URL" >&2; exit 2; }
command -v playwright >/dev/null || { echo "playwright is required" >&2; exit 127; }

shot=$(mktemp --suffix=.png)
trap 'rm -f "$shot"' EXIT
playwright screenshot --browser chromium --wait-for-timeout 250 "$1" "$shot"
test -s "$shot"
echo "playwright smoke passed: $1"
