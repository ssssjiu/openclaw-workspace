#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -lt 1 || $# -gt 2 ]]; then printf 'usage: %s <state.json> [stop-file]\n' "$0" >&2; exit 2; fi
state="$1"
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
stop_file="${2:-$root/loops/STOP}"
fail() { printf 'LOOP_STATE_BLOCKED: %s\n' "$1" >&2; exit 2; }
[[ -f "$state" ]] || fail 'state file missing'
[[ ! -L "$state" ]] || fail 'state file must not be a symlink'
jq -e . "$state" >/dev/null 2>&1 || fail 'state is not valid JSON'
jq -e '
  .schemaVersion == 1 and (.runId|type) == "string" and (.runId|length) > 0 and
  (.taskId|type) == "string" and (.taskId|length) > 0 and
  (.status|IN("QUEUED","PREFLIGHT","EXECUTING","VERIFYING","DELIVERING","APPROVED","SUCCEEDED","RETRY","NEEDS_WORK","BLOCKED","BLOCKED_EVALUATION")) and
  (.currentStep|type) == "string" and (.currentStep|length) > 0 and
  (.attempt|type) == "number" and (.attempt >= 0) and
  (.maxAttempts|type) == "number" and (.maxAttempts >= 1) and (.attempt <= .maxAttempts) and
  (.retryCount|type) == "number" and (.retryCount >= 0) and (.retryCount <= .budgets.maxRetries) and
  (.toolActions|type) == "number" and (.toolActions >= 0) and (.toolActions <= .budgets.maxToolActions) and
  (.tokenUsage|type) == "number" and (.tokenUsage >= 0) and (.tokenUsage <= .budgets.maxTokens) and
  (.sameErrorCount|type) == "number" and (.sameErrorCount >= 0) and (.sameErrorCount <= .budgets.maxSameError) and
  (.lastErrorFingerprint|type) == "string" and
  (.budgets.maxTotalSeconds|type) == "number" and (.budgets.maxTotalSeconds >= 1) and
  (.budgets.maxToolActions|type) == "number" and (.budgets.maxToolActions >= 1) and
  (.budgets.maxRetries|type) == "number" and (.budgets.maxRetries >= 0) and
  (.budgets.maxTokens|type) == "number" and (.budgets.maxTokens >= 1) and
  (.budgets.maxSameError|type) == "number" and (.budgets.maxSameError >= 1) and
  (.checkpoint.id|type) == "string" and (.checkpoint.id|length) > 0 and
  (.checkpoint.statusAt|type) == "string" and (.checkpoint.statusAt|length) > 0 and
  (.checkpoint.createdAt|type) == "string" and (.checkpoint.createdAt|length) > 0 and
  (.evidence|type) == "array" and (.startedAt|type) == "string" and (.startedAt|length) > 0 and
  (.updatedAt|type) == "string" and (.updatedAt|length) > 0
' "$state" >/dev/null 2>&1 || fail 'schema or lifecycle invariants invalid'
[[ ! -e "$stop_file" ]] || fail 'kill switch active'
jq -e '.status == "SUCCEEDED" and (.verifier.status // "") != "PASS"' "$state" >/dev/null 2>&1 && fail 'succeeded state has no verifier PASS' || true
printf 'LOOP_STATE_PASS\n'
