#!/usr/bin/env bash
set -euo pipefail

[[ $# -ge 1 ]] || { echo "usage: $0 ROOT [fast|full]" >&2; exit 2; }
root=$(realpath "$1")
mode=${2:-fast}
[[ -d "$root" ]] || { echo "not a directory: $root" >&2; exit 2; }
[[ "$mode" == fast || "$mode" == full ]] || { echo "mode must be fast or full" >&2; exit 2; }
cd "$root"

ran=0
run() { echo "+ $*"; "$@"; ran=1; }
has_npm_script() {
  node -e 'const p=require("./package.json"); process.exit(p.scripts?.[process.argv[1]] ? 0 : 1)' "$1"
}

if [[ -f package.json ]]; then
  runner=(npm run)
  [[ -f pnpm-lock.yaml ]] && command -v pnpm >/dev/null && runner=(pnpm run)
  [[ -f yarn.lock ]] && command -v yarn >/dev/null && runner=(yarn run)
  for script in typecheck lint; do
    has_npm_script "$script" && run "${runner[@]}" "$script"
  done
  if has_npm_script test; then
    run "${runner[@]}" test
  fi
  if [[ "$mode" == full ]] && { compgen -G 'playwright.config.*' >/dev/null || has_npm_script test:e2e; }; then
    if has_npm_script test:e2e; then
      run "${runner[@]}" test:e2e
    else
      run playwright test
    fi
  fi
fi

if [[ -f pyproject.toml || -f setup.cfg || -f requirements.txt ]]; then
  if command -v pyright >/dev/null && { [[ -f pyrightconfig.json ]] || rg -q --glob '*.py' '.' .; }; then
    run pyright
  fi
  if command -v pytest >/dev/null && { [[ -d tests ]] || compgen -G 'test_*.py' >/dev/null; }; then
    run pytest -q
  fi
fi

if [[ $ran -eq 0 ]]; then
  echo "no recognized validation configuration found in $root" >&2
  exit 3
fi
