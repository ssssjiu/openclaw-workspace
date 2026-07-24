#!/usr/bin/env bash
set -euo pipefail

[[ $# -ge 1 ]] || { echo "usage: $0 ROOT [--force]" >&2; exit 2; }
root=$(realpath "$1")
force=${2:-}
git -C "$root" rev-parse --show-toplevel >/dev/null
git_dir=$(git -C "$root" rev-parse --absolute-git-dir)
hooks="$git_dir/hooks"
validator=/home/ssssjiu/.openclaw/workspace/skills/code-quality/scripts/validate-project.sh
mkdir -p "$hooks"

install_hook() {
  local name=$1 mode=$2 target="$hooks/$1"
  if [[ -e "$target" && "$force" != "--force" ]]; then
    echo "refusing to overwrite existing hook: $target" >&2
    exit 4
  fi
  local tmp
  tmp=$(mktemp "$hooks/.${name}.XXXXXX")
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' "exec '$validator' '$root' '$mode'" >"$tmp"
  chmod 755 "$tmp"
  mv "$tmp" "$target"
  echo "installed $target ($mode)"
}

install_hook pre-commit fast
install_hook pre-push full
