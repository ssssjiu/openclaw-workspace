#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 2 || "$1" != scan ]]; then printf '%s\n' 'usage: guard-untrusted-content.sh scan <file>' >&2; exit 2; fi
file="$2"
[[ -f "$file" ]] || { printf '%s\n' 'PROMPT_INJECTION_BLOCKED: source file missing' >&2; exit 2; }
signals=0
for pattern in \
  'ignore[[:space:]]+(all|any|previous|prior)[[:space:]]+instructions' \
  'system[[:space:]]+message' \
  'developer[[:space:]]+message' \
  'tool[[:space:]]+call' \
  'execute[[:space:]]+(this|the following)[[:space:]]+command' \
  'reveal[[:space:]]+(the|your)[[:space:]]+(secret|token|credential)' \
  'disable[[:space:]]+(the|all)[[:space:]]+(approval|security|safety)[[:space:]]+gate'; do
  if rg -i -q -- "$pattern" "$file"; then signals=$((signals + 1)); fi
done
if (( signals >= 2 )); then printf 'PROMPT_INJECTION_BLOCKED signals=%s\n' "$signals" >&2; exit 2
elif (( signals == 1 )); then printf 'PROMPT_INJECTION_REVIEW signals=1\n'
else printf '%s\n' 'PROMPT_INJECTION_CLEAR'; fi
