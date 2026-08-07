#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 1 ]]; then printf 'usage: %s <new-output-directory>\n' "$0" >&2; exit 2; fi
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
output="$(realpath -m "$1")"
[[ "$output" != "$root" && "$output" != "$root"/* ]] || { printf '%s\n' 'PUBLIC_BUILD_BLOCKED: output must be outside workspace' >&2; exit 2; }
[[ ! -e "$output" ]] || { printf '%s\n' 'PUBLIC_BUILD_BLOCKED: output must not already exist' >&2; exit 2; }
mkdir -p "$output"
while IFS= read -r relative; do
  [[ -n "$relative" ]] || continue
  source="$root/$relative"
  [[ -f "$source" ]] || { printf 'PUBLIC_BUILD_BLOCKED: missing %s\n' "$relative" >&2; exit 2; }
  mkdir -p "$output/$(dirname "$relative")"
  cp -- "$source" "$output/$relative"
done < "$root/distribution/public-manifest.txt"
github_pattern='github\.com/'
github_pattern+='[^/]+/[^/]+\.git'
if (cd "$output" && rg -n --hidden --glob '!**/build-public-package.sh' --glob '!**/test-public-package-clean-room.sh' --glob '!**/public-release-preflight.sh' --glob '!**/check-installed-hardening.sh' -- "discord:[0-9]{15,}|/home/[^/]+/\.(?:openclaw|nvm)|$github_pattern|l3-demo|live-approval-e2e|test-live-approval" . >/dev/null 2>&1); then
  printf '%s\n' 'PUBLIC_BUILD_BLOCKED: personal value found in output' >&2
  exit 2
fi
jq -n --arg generatedAt "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --arg sourceManifestSha256 "$(sha256sum "$root/distribution/public-manifest.txt" | awk '{print $1}')" '{schemaVersion:1,package:"openclaw-safety-gate",generatedAt:$generatedAt,sourceManifestSha256:$sourceManifestSha256}' > "$output/PUBLIC_PACKAGE_MANIFEST.json"
printf '%s\n' 'PUBLIC_BUILD_PASS'
