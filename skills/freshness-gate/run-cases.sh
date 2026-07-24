#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
validator="$root/validate-evidence.sh"
pass=0; blocked=0
if "$validator" "$root/fixtures/time-sensitive.example.json" >/dev/null; then pass=$((pass+1)); else printf '%s\n' 'valid freshness fixture unexpectedly failed' >&2; exit 2; fi
if "$validator" "$root/fixtures/time-sensitive-invalid.example.json" >/dev/null 2>&1; then printf '%s\n' 'invalid freshness fixture unexpectedly passed' >&2; exit 2; else blocked=$((blocked+1)); fi
printf 'FRESHNESS_CASES_PASS valid=%s blocked_invalid=%s\n' "$pass" "$blocked"
