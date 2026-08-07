#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -lt 1 || $# -gt 2 ]]; then printf 'usage: %s <loops-root> [stop-file]\n' "$0" >&2; exit 2; fi
loops_root="$(realpath "$1")"
stop_file="${2:-$loops_root/STOP}"
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
[[ -d "$loops_root" ]] || { printf 'RECOVERY_SCAN_BLOCKED: loops root missing\n' >&2; exit 2; }
tmp="$(mktemp /tmp/openclaw-recovery-scan.XXXXXX)"
trap 'gio trash "$tmp" >/dev/null 2>&1 || rm -f -- "$tmp"' EXIT
printf '[]\n' > "$tmp"
while IFS= read -r state; do
  [[ -n "$state" ]] || continue
  if ! bash "$root/verification/validate-loop-state.sh" "$state" "$stop_file" >/dev/null 2>&1; then
    status="$(jq -r '.status // "INVALID"' "$state" 2>/dev/null || printf INVALID)"
    if [[ -e "$stop_file" ]]; then reason="KILL_SWITCH_ACTIVE"; else reason="STATE_INVALID_OR_BUDGET_EXCEEDED"; fi
    item="$(jq -n --arg path "$state" --arg status "$status" --arg reason "$reason" '{stateFile:$path,status:$status,recovery:"REQUIRES_REVIEW",reason:$reason}')"
  else
    status="$(jq -r '.status' "$state")"
    case "$status" in SUCCEEDED|NEEDS_WORK|BLOCKED|BLOCKED_EVALUATION) continue ;; esac
    item="$(jq -n --arg path "$state" --arg status "$status" '{stateFile:$path,status:$status,recovery:"REQUIRES_EXPLICIT_RESUME",reason:"automatic resume is disabled"}')"
  fi
  jq --argjson item "$item" '. + [$item]' "$tmp" > "$tmp.next" && mv -f -- "$tmp.next" "$tmp"
done < <(find "$loops_root" -mindepth 2 -maxdepth 4 -type f -name state.json -print 2>/dev/null | sort)
candidates="$(cat "$tmp")"
if [[ "$(jq 'length' <<<"$candidates")" -gt 0 ]]; then
  jq -n --argjson candidates "$candidates" '{status:"RECOVERY_REQUIRED",automaticResume:false,candidates:$candidates,mutationCount:0}'
  exit 1
fi
jq -n '{status:"RECOVERY_CLEAR",automaticResume:false,candidates:[],mutationCount:0}'
