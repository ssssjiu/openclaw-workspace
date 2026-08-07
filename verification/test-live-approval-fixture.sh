#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
packet="$(bash "$root/verification/live-approval-preflight.sh")" || { printf 'LIVE_APPROVAL_FIXTURE_TEST_BLOCKED: preflight failed\n' >&2; exit 2; }
run_dir="$(jq -r .runDir <<<"$packet")"; target="$(jq -r .target <<<"$packet")"; fixture_root="$(dirname "$target")"
[[ -d "$run_dir" && -f "$target" ]] || { printf 'LIVE_APPROVAL_FIXTURE_TEST_BLOCKED: fixture did not survive preflight\n' >&2; exit 2; }
ledger_path="$run_dir/test-ledger.json"
receipt_path="$(mktemp /tmp/openclaw-live-approval-receipt.XXXXXX.json)"
trap 'rm -f -- "$receipt_path"' EXIT
entries='[{"name":"preflight","status":"PREFLIGHT_PASS","sha256":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"},{"name":"identity","status":"IDENTITY_PASS","sha256":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"},{"name":"delivery","status":"PASS","sha256":"cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"},{"name":"apply","status":"APPLY_PASS","sha256":"dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd"},{"name":"verification","status":"VERIFY_PASS","sha256":"eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee"},{"name":"evaluator-result","status":"PASS","sha256":"ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff"}]'
jq -n --arg runDir "$run_dir" --arg target "$target" --argjson entries "$entries" '{schemaVersion:1,status:"EVIDENCE_LEDGER_PASS",runDir:$runDir,target:$target,flowId:"fixture-flow",approvalId:"fixture-approval",approver:"discord:123456789",mutationCount:1,entries:$entries}' > "$ledger_path"
rollback_packet="$(jq -n --arg target "$target" --arg ledgerPath "$ledger_path" '{target:$target,ledgerPath:$ledgerPath}')"
OPENCLAW_LIVE_APPROVAL_RECEIPT_PATH="$receipt_path" bash "$root/verification/live-approval-rollback.sh" <<<"$rollback_packet" >/dev/null || { printf 'LIVE_APPROVAL_FIXTURE_TEST_BLOCKED: cleanup failed\n' >&2; exit 2; }
[[ ! -e "$fixture_root" ]] || { printf 'LIVE_APPROVAL_FIXTURE_TEST_BLOCKED: fixture remained after rollback\n' >&2; exit 2; }
bash "$root/verification/validate-live-approval-receipt.sh" "$receipt_path" >/dev/null || { printf 'LIVE_APPROVAL_FIXTURE_TEST_BLOCKED: receipt invalid\n' >&2; exit 2; }
printf 'LIVE_APPROVAL_FIXTURE_TEST_PASS\n'
