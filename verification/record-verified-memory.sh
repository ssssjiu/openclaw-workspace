#!/usr/bin/env bash
set -u -o pipefail
[[ $# -eq 1 ]] || { printf 'usage: %s <memory-entry.json>\n' "$0" >&2; exit 2; }
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
entry="$1"
bash "$root/verification/validate-memory-entry.sh" "$entry" >/dev/null || exit $?
memory_file="${OPENCLAW_MEMORY_FILE:-$root/memory/verified-facts.jsonl}"
memory_dir="$(dirname "$memory_file")"
mkdir -p "$memory_dir"
lock="$memory_file.lock"
(
  flock -n 9 || { printf 'MEMORY_ENTRY_BLOCKED: memory lock unavailable\n' >&2; exit 2; }
  jq -c . "$entry" >> "$memory_file" || { printf 'MEMORY_ENTRY_BLOCKED: append failed\n' >&2; exit 2; }
) 9>"$lock"
status=$?
gio trash "$lock" >/dev/null 2>&1 || rm -f -- "$lock"
(( status == 0 )) || exit "$status"
printf 'MEMORY_ENTRY_RECORDED file=%s\n' "$memory_file"
