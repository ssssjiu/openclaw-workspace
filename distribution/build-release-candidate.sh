#!/usr/bin/env bash
set -u -o pipefail
if [[ $# -ne 1 ]]; then printf 'usage: %s <new-archive-path>\n' "$0" >&2; exit 2; fi
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
archive="$(realpath -m "$1")"
[[ "$archive" != "$root" && "$archive" != "$root"/* ]] || { printf '%s\n' 'RELEASE_BLOCKED: archive must be outside workspace' >&2; exit 2; }
[[ ! -e "$archive" ]] || { printf '%s\n' 'RELEASE_BLOCKED: archive already exists' >&2; exit 2; }
tmp="$(mktemp -d /tmp/openclaw-release.XXXXXX)"
trap 'rm -rf "$tmp"' EXIT
package="$tmp/openclaw-safety-gate"
bash "$root/distribution/build-public-package.sh" "$package"
bash "$root/verification/public-secret-scan.sh" "$package"
tar -C "$tmp" -czf "$archive" openclaw-safety-gate
sha256sum "$archive" > "$archive.sha256"
printf '%s\n' "RELEASE_CANDIDATE_PASS archive=$archive"
