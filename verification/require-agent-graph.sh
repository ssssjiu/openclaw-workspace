#!/usr/bin/env bash
set -u -o pipefail

if [[ $# -ne 2 ]]; then
  printf 'usage: %s <graph-id> <session-key>\n' "$0" >&2
  exit 2
fi
graph_id="$1"
session_key="$2"
registry="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/loops/graph-registry.sh"
[[ -n "$graph_id" && -n "$session_key" ]] || { printf '%s\n' 'BLOCKED_GRAPH_REQUIRED: caller did not provide graph binding' >&2; exit 2; }
bash "$registry" inspect "$graph_id" "$session_key"
