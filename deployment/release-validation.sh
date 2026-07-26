#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
image="openclaw-workspace:release-${GITHUB_SHA:-local}"
trap 'docker rm -f "openclaw-release-validation-$$" >/dev/null 2>&1 || true; docker image rm "$image" >/dev/null 2>&1 || true; rm -rf "$tmp"' EXIT

docker build -f "$root/deployment/Dockerfile" -t "$image" "$root" >/dev/null
bash "$root/deployment/staging-smoke.sh" "$image" >/dev/null
docker save "$image" -o "$tmp/image.tar"
sha256="$(sha256sum "$tmp/image.tar" | awk '{print $1}')"

jq -n \
  --arg image "$image" \
  --arg sha256 "$sha256" \
  '{status:"LOCAL_RELEASE_VALIDATION_PASS",image:$image,artifactSha256:$sha256,artifactRetained:false,externalEffects:["Docker build and smoke test executed in isolated runner only","no registry upload","no external deployment","no Google Cloud access"]}'
