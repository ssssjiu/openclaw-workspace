#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 1 ]]; then printf 'usage: %s <new-output-directory>\n' "$0" >&2; exit 2; fi
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
output="$(realpath -m "$1")"
[[ ! -e "$output" ]] || { printf '%s\n' 'QA_BUILD_BLOCKED: output must not already exist' >&2; exit 2; }
mkdir -p "$output"
while IFS= read -r relative; do
  [[ -n "$relative" ]] || continue
  source="$root/$relative"
  [[ -f "$source" ]] || { printf 'QA_BUILD_BLOCKED: missing %s\n' "$relative" >&2; exit 2; }
  mkdir -p "$output/$(dirname "$relative")"
  cp -- "$source" "$output/$relative"
done < "$root/distribution/qa-manifest.txt"
if rg -n --hidden -- 'discord:[0-9]{15,}|/home/[^/]+/\.(?:openclaw|nvm)|BEGIN (?:RSA|OPENSSH|EC|PGP) PRIVATE KEY|(?:DISCORD_BOT_TOKEN|OPENAI_API_KEY|GITHUB_TOKEN)=' "$output" >/dev/null 2>&1; then
  printf '%s\n' 'QA_BUILD_BLOCKED: personal value or secret found in fixture package' >&2
  exit 2
fi
printf '%s\n' 'QA_BUILD_PASS'
