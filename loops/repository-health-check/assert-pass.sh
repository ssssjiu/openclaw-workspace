#!/usr/bin/env bash
set -u -o pipefail

input="$(cat)"
report="$(printf '%s\n' "$input" | sed -n 's/^report=//p' | tail -1)"

if [[ -z "$report" ]]; then
  printf '%s\n' '{"status":"BLOCKED","reason":"health runner did not return a report path"}'
  exit 2
fi

if [[ ! -f "$report" ]]; then
  printf '%s\n' "{\"status\":\"BLOCKED\",\"reason\":\"report not found\",\"report\":\"$report\"}"
  exit 2
fi

if grep -q -- '- Status: PASS' "$report"; then
  printf '%s\n' "{\"status\":\"PASS\",\"report\":\"$report\"}"
  exit 0
fi

printf '%s\n' "{\"status\":\"NEEDS_WORK\",\"report\":\"$report\"}"
exit 1
