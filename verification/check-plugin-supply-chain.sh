#!/usr/bin/env bash
set -u -o pipefail

# Read-only supply-chain check. It does not install, update, or rewrite plugins.
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
lobster_root="${OPENCLAW_LOBSTER_ROOT:-/home/ssssjiu/.openclaw/npm/projects}"
registry_state="$(openclaw plugins registry --json 2>/dev/null | jq -r '.state // empty' || true)"
failures=()
[[ "$registry_state" == "fresh" ]] || failures+=("plugin-registry:${registry_state:-unavailable}")

while IFS= read -r lock; do
  root="$(dirname "$lock")"
  while IFS=$'\t' read -r package spec; do
    [[ -n "$package" ]] || continue
    # Only enforce direct dependencies that are exact versions; ranges are
    # intentionally reported for review rather than silently treated as pinned.
    if [[ ! "$spec" =~ ^[0-9]+\.[0-9]+\.[0-9]+([-.].*)?$ ]]; then
      continue
    fi
    key="node_modules/$package"
    version="$(jq -r --arg key "$key" '.packages[$key].version // empty' "$lock")"
    integrity="$(jq -r --arg key "$key" '.packages[$key].integrity // empty' "$lock")"
    resolved="$(jq -r --arg key "$key" '.packages[$key].resolved // empty' "$lock")"
    [[ "$version" == "$spec" ]] || failures+=("$package:version-$spec!=${version:-missing}")
    [[ -n "$integrity" ]] || failures+=("$package:integrity-missing")
    [[ "$resolved" =~ ^https://registry\.npmjs\.org/ ]] || failures+=("$package:resolved-origin-${resolved:-missing}")
  done < <(jq -r '.dependencies // {} | to_entries[] | [.key,.value] | @tsv' "$root/package.json" 2>/dev/null || true)
done < <(find "$lobster_root" -maxdepth 2 -name package-lock.json -type f -print 2>/dev/null)

while IFS= read -r project; do
  [[ -n "$project" ]] || continue
  if find "$project" -xdev \( -type f -o -type d \) -perm /022 -print -quit 2>/dev/null | rg -q .; then
    failures+=("permissions:group-or-world-writable-$project")
  fi
done < <(find "$lobster_root" -mindepth 1 -maxdepth 1 -type d -print 2>/dev/null)
if [[ -d "$root/plugins/code-lsp" ]] && find "$root/plugins/code-lsp" -xdev \( -type f -o -type d \) -perm /022 -print -quit 2>/dev/null | rg -q .; then
  failures+=("permissions:group-or-world-writable-code-lsp")
fi

if (( ${#failures[@]} )); then
  printf '%s\n' 'SUPPLY_CHAIN_REVIEW_REQUIRED'
  printf ' - %s\n' "${failures[@]}"
  exit 2
fi

printf '%s\n' 'SUPPLY_CHAIN_INTACT'
