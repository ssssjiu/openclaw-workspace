#!/usr/bin/env bash
set -u -o pipefail

if [[ $# -ne 3 ]]; then
  printf 'usage: %s <run-dir> <result-json> <manifest-json>\n' "$0" >&2
  exit 2
fi
run_dir="$(realpath "$1")"
result="$2"
manifest="$3"
fail() { printf 'EVALUATOR_CONTRACT_BLOCKED: %s\n' "$1" >&2; exit 2; }
[[ -d "$run_dir" ]] || fail 'run directory missing'
[[ -f "$result" ]] || fail 'evaluator result missing'
[[ -f "$manifest" ]] || fail 'evidence manifest missing'
jq -e 'type == "object" and (.taskId|type=="string") and (.status|IN("PASS","NEEDS_WORK","BLOCKED_EVALUATION")) and (.checks|type=="array") and (.requiredFixes|type=="array") and (.summary|type=="string")' "$result" >/dev/null || fail 'result schema invalid'
jq -e '(.checks|length > 0) and (.checks | all(type == "object" and (.criterion|type=="string" and length > 0) and (.result|IN("pass","fail","unknown")) and (.evidence|type=="string" and length > 0)))' "$result" >/dev/null || fail 'check item schema invalid or evidence missing'
jq -e 'type == "object" and (.schemaVersion == 1) and (.files|type=="array") and (.packetSha256|type=="string" and length == 64)' "$manifest" >/dev/null || fail 'manifest schema invalid'
while IFS=$'\t' read -r path expected; do
  [[ -n "$path" ]] || continue
  [[ "$path" != /* && "$path" != ../* && "$path" != */../* && "$path" != .. ]] || fail "manifest path escapes run directory: $path"
  [[ -f "$run_dir/$path" ]] || fail "manifest file missing: $path"
  resolved_run="$(realpath "$run_dir")"
  resolved_file="$(realpath "$run_dir/$path")"
  case "$resolved_file" in
    "$resolved_run"/*) ;;
    *) fail "manifest file resolves outside run directory: $path" ;;
  esac
  actual="$(sha256sum "$run_dir/$path" | awk '{print $1}')"
  [[ "$actual" == "$expected" ]] || fail "evidence hash mismatch: $path"
done < <(jq -r '.files[] | [.path,.sha256] | @tsv' "$manifest")
packet="$(jq -cS 'del(.packetSha256)' "$manifest")"
packet_sha="$(printf '%s' "$packet" | sha256sum | awk '{print $1}')"
[[ "$(jq -r .packetSha256 "$manifest")" == "$packet_sha" ]] || fail 'manifest packet hash mismatch'
if [[ "$(jq -r .status "$result")" == "PASS" ]]; then
  jq -e 'all(.checks[]; .result == "pass" and (.evidence|length > 0)) and (.requiredFixes|length == 0)' "$result" >/dev/null || fail 'PASS contains failed/unknown checks, missing evidence, or required fixes'
fi
printf '%s\n' 'EVALUATOR_CONTRACT_PASS'
