#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 2 ]]; then printf 'usage: %s <decision.json> <request.json>\n' "$0" >&2; exit 2; fi
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$root/verification/runtime-config.sh"
decision="$1"; request="$2"
jq empty "$decision" >/dev/null 2>&1 || { printf '%s\n' 'BLOCKED_PLUGIN_APPROVAL: decision JSON invalid' >&2; exit 2; }
jq empty "$request" >/dev/null 2>&1 || { printf '%s\n' 'BLOCKED_PLUGIN_APPROVAL: request JSON invalid' >&2; exit 2; }
jq -e '.decision == "allow-once" and (.resolvedBy|type)=="string" and (.resolvedBy|length)>0' "$decision" >/dev/null 2>&1 || { printf '%s\n' 'BLOCKED_PLUGIN_APPROVAL: decision is not allow-once' >&2; exit 2; }
resolved="$(jq -r '.resolvedBy' "$decision")"
[[ "$resolved" == "$OPENCLAW_APPROVER_ID" || "$resolved" == "Chat approval ($OPENCLAW_APPROVER_ID)" ]] || { printf '%s\n' 'BLOCKED_PLUGIN_APPROVAL: resolvedBy mismatch' >&2; exit 2; }
jq -e --arg approver "$OPENCLAW_APPROVER_ID" '(.operation|type)=="string" and (.runDir|type)=="string" and (.flowId|type)=="string" and (.approvalId|type)=="string" and .approver==$approver and (.targetHash|test("^[a-f0-9]{64}$"))' "$request" >/dev/null 2>&1 || { printf '%s\n' 'BLOCKED_PLUGIN_APPROVAL: request binding invalid' >&2; exit 2; }
printf '%s\n' 'PLUGIN_APPROVAL_ENVELOPE_PASS'
