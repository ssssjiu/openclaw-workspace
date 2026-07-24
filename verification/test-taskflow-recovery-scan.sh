#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tmp="$(mktemp -d /tmp/openclaw-taskflow-recovery.XXXXXX)"
mkdir -p "$tmp/registry/entries/request-hash"
jq -n '{flows:[{flowId:"flow-recovery-fixture",status:"queued",revision:0,currentStep:"run_lobster"}]}' > "$tmp/flows.json"
jq -n '{status:"BOUND",requestId:"recovery-fixture",flowId:"flow-recovery-fixture"}' > "$tmp/registry/entries/request-hash/record.json"
output="$tmp/result.json"
bash "$root/taskflow-recovery-scan.sh" "$tmp/flows.json" "$tmp/registry/entries" > "$output" && { printf '%s\n' 'RECOVERY_SCAN_BLOCKED: queued candidate was not surfaced' >&2; exit 2; } || status=$?
[[ "$status" -eq 1 ]] || { printf '%s\n' 'RECOVERY_SCAN_BLOCKED: unexpected scanner exit' >&2; exit 2; }
jq -e '.status=="RECOVERY_REQUIRED" and .automaticResume==false and .mutationCount==0 and (.candidates|length)==1 and .candidates[0].recovery=="REQUIRES_EXPLICIT_RESUME"' "$output" >/dev/null || { printf '%s\n' 'RECOVERY_SCAN_BLOCKED: candidate contract invalid' >&2; exit 2; }
printf '%s\n' '{"status":"PASS","scenario":"gateway-restart-recovery-scan","automaticResume":false,"candidate":"REQUIRES_EXPLICIT_RESUME","mutationCount":0}'
