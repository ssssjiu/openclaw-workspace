#!/usr/bin/env bash
set -u -o pipefail
image="${1:-openclaw-workspace:staging}"
name="openclaw-staging-smoke-$$"
cleanup() { docker rm -f "$name" >/dev/null 2>&1 || true; }
trap cleanup EXIT
docker run -d --name "$name" -p 18080:8080 "$image" >/dev/null
for _ in $(seq 1 20); do
  if curl -fsS http://127.0.0.1:18080/health | jq -e '.status=="ok" and .environment=="staging"' >/dev/null 2>&1; then
    printf '%s\n' 'STAGING_SMOKE_PASS'
    exit 0
  fi
  sleep 1
done
printf '%s\n' 'STAGING_SMOKE_FAIL' >&2
docker logs "$name" >&2 || true
exit 1
