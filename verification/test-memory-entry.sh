#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d /tmp/openclaw-memory-entry.XXXXXX)"
trap 'gio trash "$tmp" >/dev/null 2>&1 || rm -rf -- "$tmp"' EXIT
jq -n '{schemaVersion:1,status:"VERIFIED",claim:"bounded verifier passed",runId:"memory-fixture",recordedAt:"2026-07-27T00:00:00Z",evidence:[{type:"file",location:"verification/result.json",sha256:("a"*64)}]}' > "$tmp/valid.json"
bash "$root/verification/validate-memory-entry.sh" "$tmp/valid.json" >/dev/null || { printf 'MEMORY_ENTRY_TEST_BLOCKED: valid fact rejected\n' >&2; exit 2; }
OPENCLAW_MEMORY_FILE="$tmp/verified-facts.jsonl" bash "$root/verification/record-verified-memory.sh" "$tmp/valid.json" >/dev/null || { printf 'MEMORY_ENTRY_TEST_BLOCKED: valid fact not recorded\n' >&2; exit 2; }
[[ "$(wc -l < "$tmp/verified-facts.jsonl")" == 1 ]] || { printf 'MEMORY_ENTRY_TEST_BLOCKED: record count invalid\n' >&2; exit 2; }
jq '.status="INFERRED"' "$tmp/valid.json" > "$tmp/inferred.json"
if bash "$root/verification/validate-memory-entry.sh" "$tmp/inferred.json" >/dev/null 2>&1; then printf 'MEMORY_ENTRY_TEST_BLOCKED: inferred fact accepted\n' >&2; exit 2; fi
printf 'MEMORY_ENTRY_TEST_PASS\n'
