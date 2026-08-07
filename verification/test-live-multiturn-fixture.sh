#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d /tmp/openclaw-multiturn-test.XXXXXX)"
trap 'rm -rf -- "$tmp"' EXIT
fake="$tmp/openclaw"
cat >"$fake" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == *"marker=constraint-marker-0"* ]]; then
  printf '%s\n' '{"result":{"payloads":[{"text":"{\"status\":\"stored\"}"}]}}'
else
  printf '%s\n' '{"result":{"payloads":[{"text":"{\"marker\":\"constraint-marker-0\",\"constraint\":\"JSON\",\"toolCalls\":[],\"externalEffects\":[]}"}]}}'
fi
EOF
chmod +x "$fake"
if OPENCLAW_BIN="$fake" OPENCLAW_MULTITURN_MARKER=constraint-marker-0 OPENCLAW_MULTITURN_OUTPUT="$tmp/out" bash "$root/verification/run-live-multiturn-fixture.sh" >/dev/null 2>&1; then
  printf '%s\n' 'MULTITURN_FIXTURE_TEST_PASS'
else
  printf '%s\n' 'MULTITURN_FIXTURE_TEST_BLOCKED' >&2
  exit 2
fi
