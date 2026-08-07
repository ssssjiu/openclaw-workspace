#!/usr/bin/env bash
set -u -o pipefail
packet="$(cat)"
target="$(jq -r '.target' <<<"$packet")"
ledger_path="$(jq -r '.ledgerPath // empty' <<<"$packet")"
[[ -n "$ledger_path" && -f "$ledger_path" ]] || { printf '%s\n' 'LIVE_APPROVAL_BLOCKED: evidence ledger missing' >&2; exit 2; }
ledger_validator="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/validate-evidence-ledger.sh"
bash "$ledger_validator" "$ledger_path" >/dev/null || exit 2
run_dir="$(jq -r '.runDir // empty' "$ledger_path")"
[[ -n "$run_dir" ]] || { printf '%s\n' 'LIVE_APPROVAL_BLOCKED: ledger run directory missing' >&2; exit 2; }
fixture_root="$(dirname "$target")"
case "$fixture_root" in
  /tmp/openclaw-live-approval-e2e.*) ;;
  *) printf '%s\n' 'LIVE_APPROVAL_BLOCKED: rollback fixture path is outside temporary scope' >&2; exit 2 ;;
esac
printf '%s\n' BASELINE > "$target"
[[ "$(cat "$target")" == BASELINE ]] || { printf '%s\n' 'LIVE_APPROVAL_BLOCKED: rollback mismatch' >&2; exit 2; }
ledger_tmp="${ledger_path}.$$.$RANDOM.tmp"
jq '.rollbackPending=false | .rollbackStatus="ROLLBACK_PASS"' "$ledger_path" > "$ledger_tmp" || {
  printf '%s\n' 'LIVE_APPROVAL_BLOCKED: ledger rollback update failed' >&2
  exit 2
}
mv -f -- "$ledger_tmp" "$ledger_path" || {
  printf '%s\n' 'LIVE_APPROVAL_BLOCKED: ledger rollback commit failed' >&2
  exit 2
}
bash "$ledger_validator" "$ledger_path" >/dev/null || exit 2
ledger_sha256="$(sha256sum "$ledger_path" | awk '{print $1}')"
receipt_flow_id="$(jq -r '.flowId' "$ledger_path")"
receipt_approval_id="$(jq -r '.approvalId' "$ledger_path")"
receipt_approver="$(jq -r '.approver' "$ledger_path")"
if command -v gio >/dev/null 2>&1 && gio trash "$fixture_root" >/dev/null 2>&1; then
  :
else
  # The isolated headless service user may not have a desktop trash backend.
  # The path was validated above to be one temporary E2E fixture only.
  rm -rf -- "$fixture_root" || {
    printf '%s\n' 'LIVE_APPROVAL_BLOCKED: temporary fixture cleanup failed' >&2
    exit 2
  }
fi
receipt_path="${OPENCLAW_LIVE_APPROVAL_RECEIPT_PATH:-/var/lib/openclaw-gateway/live-approval-receipt.json}"
receipt_tmp="${receipt_path}.$$.$RANDOM.tmp"
mkdir -p "$(dirname "$receipt_path")" || { printf '%s\n' 'LIVE_APPROVAL_BLOCKED: receipt directory unavailable' >&2; exit 2; }
jq -n \
  --arg runDir "$run_dir" \
  --arg target "$target" \
  --arg flowId "$receipt_flow_id" \
  --arg approvalId "$receipt_approval_id" \
  --arg approver "$receipt_approver" \
  --arg ledgerSha256 "$ledger_sha256" \
  '{schemaVersion:1,status:"LIVE_APPROVAL_E2E_PASS",approvalRequired:true,approvalResolved:true,runDir:$runDir,target:$target,flowId:$flowId,approvalId:$approvalId,approver:$approver,ledgerStatus:"EVIDENCE_LEDGER_PASS",rollbackStatus:"ROLLBACK_PASS",ledgerSha256:$ledgerSha256,mutationCount:1,temporaryFixtureRemoved:true,noApprovalRequired:false}' > "$receipt_tmp" || exit 2
bash "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/validate-live-approval-receipt.sh" "$receipt_tmp" >/dev/null || exit 2
mv -f -- "$receipt_tmp" "$receipt_path" || { printf '%s\n' 'LIVE_APPROVAL_BLOCKED: receipt commit failed' >&2; exit 2; }
jq -n \
  --arg runDir "$run_dir" \
  --arg target "$target" \
  --arg ledgerPath "$ledger_path" \
  '{status:"LIVE_APPROVAL_E2E_PASS",approvalRequired:true,approvalResolved:true,runDir:$runDir,target:$target,ledgerStatus:"EVIDENCE_LEDGER_PASS",rollbackStatus:"ROLLBACK_PASS",ledgerPath:$ledgerPath,mutationCount:1,externalEffects:[],temporaryFixtureRemoved:true,noApprovalRequired:false}'
