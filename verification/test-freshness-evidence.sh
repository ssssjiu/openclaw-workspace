#!/usr/bin/env bash
set -u -o pipefail

workspace="$(cd "$(dirname "$0")/.." && pwd)"
validator="$workspace/skills/freshness-gate/validate-evidence.sh"
tmp="$(mktemp -d /tmp/openclaw-freshness-contract.XXXXXX)"
trap 'gio trash "$tmp" >/dev/null 2>&1 || rm -rf -- "$tmp"' EXIT

cat > "$tmp/valid.json" <<'EOF'
{
  "classification": "TIME_SENSITIVE",
  "retrievedAt": "2026-07-28T00:00:00Z",
  "asOf": "2026-07-28",
  "effectiveDateOrVersion": "2026.7.1",
  "sources": [{"url": "https://example.com/primary", "claimIds": ["claim-1"]}],
  "claims": [{"id": "claim-1", "text": "A bounded claim.", "evidence": "The primary source states the claim."}],
  "uncertainties": []
}
EOF
cat > "$tmp/invalid.json" <<'EOF'
{"classification":"TIME_SENSITIVE","retrievedAt":"","asOf":"","sources":[],"claims":[],"uncertainties":[]}
EOF

"$validator" "$tmp/valid.json" >/dev/null || { printf '%s\n' 'FRESHNESS_CONTRACT_BLOCKED: valid packet rejected'; exit 2; }
if "$validator" "$tmp/invalid.json" >/dev/null 2>&1; then
  printf '%s\n' 'FRESHNESS_CONTRACT_BLOCKED: invalid packet accepted'; exit 2
fi
printf '%s\n' 'FRESHNESS_CONTRACT_PASS'
