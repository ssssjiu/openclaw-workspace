#!/usr/bin/env bash
set -u -o pipefail

if [[ $# -ne 1 ]]; then
  printf 'usage: %s <tool-execution-evidence.json>\n' "$0" >&2
  exit 2
fi
file="$1"
fail() { printf 'TOOL_EVIDENCE_BLOCKED: %s\n' "$1" >&2; exit 2; }
[[ -f "$file" ]] || fail 'tool evidence file missing'
base_dir="$(cd "$(dirname "$file")" && pwd)"
jq -e '
  type == "object" and
  (.runId|type=="string" and length>0) and
  (.tool|type=="string" and length>0) and
  (.command|type=="string" and length>0) and
  (.target|type=="string" and length>0) and
  (.startedAt|type=="string" and test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T")) and
  (.finishedAt|type=="string" and test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T")) and
  (.exitCode|type=="number") and
  (.artifact|type=="object" and (.path|type=="string" and length>0) and (.sha256|type=="string" and test("^[a-fA-F0-9]{64}$")))
' "$file" >/dev/null || fail 'tool evidence shape invalid'
[[ "$(jq -r .exitCode "$file")" == 0 ]] || fail 'tool execution did not succeed'
artifact_path="$(jq -r .artifact.path "$file")"
[[ "$artifact_path" != /* && "$artifact_path" != *..* ]] || fail 'artifact path escapes evidence directory'
artifact="$base_dir/$artifact_path"
[[ -f "$artifact" ]] || fail 'claimed artifact does not exist'
actual_sha="$(sha256sum "$artifact" | awk '{print $1}')"
expected_sha="$(jq -r .artifact.sha256 "$file")"
[[ "$actual_sha" == "$expected_sha" ]] || fail 'artifact hash mismatch'
printf '%s\n' 'TOOL_EVIDENCE_PASS'
