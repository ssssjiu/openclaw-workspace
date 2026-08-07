#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d /tmp/openclaw-session-lease-test.XXXXXX)"
trap 'gio trash "$tmp" >/dev/null 2>&1 || rm -rf -- "$tmp"' EXIT
lease_root="$tmp/leases"
session_key="agent:main:concurrency-fixture"

set +e
bash "$root/loops/session-lease.sh" acquire "$lease_root" "$session_key" owner-a > "$tmp/a.out" 2> "$tmp/a.err" &
a_pid=$!
bash "$root/loops/session-lease.sh" acquire "$lease_root" "$session_key" owner-b > "$tmp/b.out" 2> "$tmp/b.err" &
b_pid=$!
wait "$a_pid"; a_status=$?
wait "$b_pid"; b_status=$?
set -e

(( (a_status == 0 && b_status == 3) || (a_status == 3 && b_status == 0) )) || {
  printf 'SESSION_CONCURRENCY_TEST_BLOCKED: statuses=%s,%s\n' "$a_status" "$b_status" >&2
  exit 2
}
owner="$(bash "$root/loops/session-lease.sh" inspect "$lease_root" "$session_key" | jq -r .ownerId)"
bash "$root/loops/session-lease.sh" release "$lease_root" "$session_key" "$owner" >/dev/null || exit 2
if find "$lease_root" -mindepth 1 -print -quit 2>/dev/null | rg -q .; then
  printf '%s\n' 'SESSION_CONCURRENCY_TEST_BLOCKED: lease retained' >&2
  exit 2
fi
printf '%s\n' 'SESSION_CONCURRENCY_TEST_PASS'
