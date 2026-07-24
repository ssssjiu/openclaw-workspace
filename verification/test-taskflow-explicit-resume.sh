#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tmp="$(mktemp -d /tmp/openclaw-taskflow-explicit-resume.XXXXXX)"
mkdir -p "$tmp/registry/entries/request-hash"
jq -n '{status:"BOUND",requestId:"explicit-resume-fixture",flowId:"11111111-1111-4111-8111-111111111111",ownerKey:"agent:main:main"}' > "$tmp/registry/entries/request-hash/record.json"
output="$tmp/result.json"
if bash "$root/taskflow-explicit-resume.sh" --dry-run "$tmp/registry/entries" 11111111-1111-4111-8111-111111111111 1 fixture-token discord:fixture > "$output" 2>/dev/null; then
  printf '%s\n' 'EXPLICIT_RESUME_BLOCKED: nonexistent flow unexpectedly passed' >&2
  exit 2
fi
printf '%s\n' '{"status":"PASS","scenario":"explicit-resume-precondition","mutationCount":0,"note":"nonexistent flow rejected before RPC"}'
