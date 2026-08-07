#!/usr/bin/env bash
set -euo pipefail

usage() {
  echo "usage: safe_run.sh JOB_DIR [--timeout SECONDS] -- COMMAND [ARG...]" >&2
  exit 2
}

[[ $# -ge 3 ]] || usage

workspace="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
jobs_root="$workspace/sandbox-jobs"
job_arg=$1
shift
limit=120

if [[ ${1:-} == "--timeout" ]]; then
  [[ $# -ge 4 && $2 =~ ^[1-9][0-9]{0,3}$ ]] || usage
  limit=$2
  (( limit <= 900 )) || { echo "timeout must be <= 900 seconds" >&2; exit 2; }
  shift 2
fi

[[ ${1:-} == "--" ]] || usage
shift
[[ $# -gt 0 ]] || usage

mkdir -p -- "$jobs_root"
job_path=$(readlink -f -- "$job_arg")
case "$job_path" in
  "$jobs_root"/*) ;;
  *) echo "job directory must be below $jobs_root" >&2; exit 1 ;;
esac
[[ -d "$job_path" && ! -L "$job_path" ]] || { echo "invalid job directory" >&2; exit 1; }

exec timeout --signal=TERM --kill-after=5 "$limit" \
  docker run --rm \
  --network none \
  --read-only \
  --cap-drop ALL \
  --security-opt no-new-privileges \
  --pids-limit 128 \
  --memory 2g \
  --memory-swap 2g \
  --cpus 2 \
  --user "$(id -u):$(id -g)" \
  --tmpfs /tmp:rw,noexec,nosuid,size=256m \
  --mount "type=bind,src=$job_path,dst=/workspace" \
  --workdir /workspace \
  openclaw-sandbox:bookworm-slim \
  "$@"
