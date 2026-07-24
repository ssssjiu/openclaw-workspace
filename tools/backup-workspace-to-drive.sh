#!/usr/bin/env bash
set -euo pipefail

workspace_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
timestamp="$(date +%Y%m%d-%H%M%S)"
archive_path="$(mktemp "/tmp/openclaw-workspace-${timestamp}-XXXXXX.tar.gz")"
trap 'rm -f "$archive_path"' EXIT

cd "$workspace_dir"

# Tracked Git files are the allowlist. Ignored runtime state, credentials,
# tokens, personal memory, and other local-only data never enter the archive.
git ls-files -z | tar --null --no-recursion --files-from=- -czf "$archive_path"

python3 tools/google-drive-upload.py "$archive_path" \
  --folder "OpenClaw Workspace Backups"
