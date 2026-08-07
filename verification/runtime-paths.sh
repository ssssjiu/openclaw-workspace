#!/usr/bin/env bash

 # Central deployment paths. Developers may override these for a local
 # checkout; executable paths must not contain a machine-specific username.
runtime_paths_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export OPENCLAW_WORKSPACE_ROOT="${OPENCLAW_WORKSPACE_ROOT:-$runtime_paths_root}"
default_lobster_root="${HOME:-/var/lib/openclaw-gateway}/.openclaw/npm/projects"
default_lobster_installed="${HOME:-/var/lib/openclaw-gateway}/.openclaw/extensions/lobster/index.js"
bundled_lobster_root="${OPENCLAW_RUNTIME_ROOT:-/opt/openclaw-runtime/openclaw}/dist/extensions"
bundled_lobster_installed="$bundled_lobster_root/lobster/index.js"
export OPENCLAW_LOBSTER_ROOT="${OPENCLAW_LOBSTER_ROOT:-$default_lobster_root}"
if [[ -z "${OPENCLAW_LOBSTER_INSTALLED:-}" ]]; then
  if [[ -f "$default_lobster_installed" ]]; then
    export OPENCLAW_LOBSTER_INSTALLED="$default_lobster_installed"
  else
    export OPENCLAW_LOBSTER_INSTALLED="$bundled_lobster_installed"
  fi
fi
