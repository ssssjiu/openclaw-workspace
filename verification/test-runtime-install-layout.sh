#!/usr/bin/env bash
set -u -o pipefail

if [[ $# -ne 1 ]]; then
  printf 'usage: %s <runtime-source>\n' "$0" >&2
  exit 2
fi

source_root="$(realpath "$1")"
if [[ -f "$source_root/openclaw/package.json" && -f "$source_root/openclaw/dist/index.js" ]]; then
  payload="$source_root/openclaw"
elif [[ -f "$source_root/package.json" && -f "$source_root/dist/index.js" ]]; then
  payload="$source_root"
else
  printf '%s\n' 'RUNTIME_LAYOUT_BLOCKED: unsupported source layout' >&2
  exit 2
fi

bash "$(dirname "$0")/check-runtime-integrity.sh" "$payload" >/dev/null || exit $?
stage="$(mktemp -d /tmp/openclaw-runtime-layout.XXXXXX)"
trap 'rm -rf -- "$stage"' EXIT
mkdir -p "$stage/runtime/openclaw"
cp -a -- "$payload/." "$stage/runtime/openclaw/"

[[ -f "$stage/runtime/openclaw/package.json" ]] || exit 2
[[ -f "$stage/runtime/openclaw/dist/index.js" ]] || exit 2
[[ -f "$stage/runtime/openclaw/dist/extensions/lobster/index.js" ]] || exit 2
bash "$(dirname "$0")/check-runtime-integrity.sh" "$stage/runtime/openclaw" >/dev/null || exit $?

printf '%s\n' 'RUNTIME_LAYOUT_PASS'
printf ' - source:%s\n' "$source_root"
printf ' - normalized:%s\n' "$stage/runtime/openclaw"
