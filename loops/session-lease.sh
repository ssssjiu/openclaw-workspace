#!/usr/bin/env bash
set -u -o pipefail

if [[ $# -lt 3 || $# -gt 4 ]]; then
  printf 'usage: %s <acquire|release|inspect> <lease-root> <session-key> [owner-id]\n' "$0" >&2
  exit 2
fi

action="$1"
root="$(realpath -m "$2")"
session_key="$3"
owner_id="${4:-}"
safe_key="$(printf '%s' "$session_key" | sha256sum | awk '{print $1}')"
lease="$root/$safe_key"
metadata="$lease/metadata.json"

case "$action" in
  acquire)
    [[ -n "$owner_id" ]] || { printf '%s\n' 'SESSION_LEASE_BLOCKED: owner id missing' >&2; exit 2; }
    mkdir -p "$root" || { printf '%s\n' 'SESSION_LEASE_BLOCKED: lease root unavailable' >&2; exit 2; }
    if ! mkdir "$lease" 2>/dev/null; then
      if [[ -f "$metadata" ]]; then
        jq -c --arg reason duplicate --arg sessionKey "$session_key" '{status:"BLOCKED_DUPLICATE",reason:$reason,sessionKey:$sessionKey,existing:.}' "$metadata" 2>/dev/null || true
      fi
      printf '%s\n' 'SESSION_LEASE_BLOCKED: session already active' >&2
      exit 3
    fi
    jq -n --arg sessionKey "$session_key" --arg ownerId "$owner_id" --arg acquiredAt "$(date -u +%Y-%m-%dT%H:%M:%SZ)" '{schemaVersion:1,status:"ACTIVE",sessionKey:$sessionKey,ownerId:$ownerId,acquiredAt:$acquiredAt}' > "$metadata" || { rmdir "$lease" 2>/dev/null || true; exit 2; }
    jq -n --arg status ACTIVE --arg sessionKey "$session_key" --arg ownerId "$owner_id" '{status:$status,sessionKey:$sessionKey,ownerId:$ownerId}'
    ;;
  release)
    [[ -f "$metadata" ]] || { printf '%s\n' 'SESSION_LEASE_BLOCKED: lease missing' >&2; exit 2; }
    [[ -n "$owner_id" ]] || { printf '%s\n' 'SESSION_LEASE_BLOCKED: owner id missing' >&2; exit 2; }
    actual="$(jq -r .ownerId "$metadata" 2>/dev/null || true)"
    [[ "$actual" == "$owner_id" ]] || { printf '%s\n' 'SESSION_LEASE_BLOCKED: owner mismatch' >&2; exit 2; }
    rm -f -- "$metadata" && rmdir "$lease" || { printf '%s\n' 'SESSION_LEASE_BLOCKED: release failed' >&2; exit 2; }
    printf '%s\n' 'SESSION_LEASE_RELEASE_PASS'
    ;;
  inspect)
    [[ -f "$metadata" ]] || { printf '%s\n' '{"status":"AVAILABLE"}'; exit 0; }
    jq . "$metadata"
    ;;
  *)
    printf '%s\n' 'SESSION_LEASE_BLOCKED: unknown action' >&2
    exit 2
    ;;
esac
