#!/usr/bin/env bash
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"
report_dir="$PWD/docs/evidence/s11/latest"
mkdir -p "$report_dir"
# These are outputs of the previous run; do not present them as results of this run.
rm -f "$report_dir"/{run-info.txt,trivy-version.json,source-sca.json,image.cdx.json,image-scan.json}
scratch=$(mktemp -d "$report_dir/.image.XXXXXX")
cache=${S11_TRIVY_CACHE_VOLUME:-}
owned_cache=0
if [ -z "$cache" ]; then cache=$(docker volume create); owned_cache=1; fi
cleanup() {
  if [ "$owned_cache" -eq 1 ]; then docker volume rm "$cache" >/dev/null 2>&1 || true; fi
  rm -rf "$scratch"
}
trap cleanup EXIT

trivy='aquasec/trivy:0.76.2@sha256:8f6bb947dbc528902e11f2f5be52f7b519f6a39d5d148f41166f2040499768fb'
syft='anchore/syft:v1.57.1@sha256:03215d0e98b661d0ecbc8575dbc14d65be1743b5de5df6410aecb7e80f95b060'
image='taskspace:s11-scan'
{
  printf 'checked_commit=%s\n' "$(git rev-parse HEAD)"
  printf 'working_tree_changes=%s\n' "$(git status --porcelain --untracked-files=normal | wc -l | tr -d ' ')"
  printf 'trivy_image=%s\nsyft_image=%s\n' "$trivy" "$syft"
  printf 'checked_at_utc=%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
} > "$report_dir/run-info.txt"

# Scan tracked manifests and lockfiles, including development dependencies.
docker run --rm --mount "type=bind,src=$PWD,dst=/src,readonly" \
  --mount "type=volume,src=$cache,dst=/cache" "$trivy" --cache-dir /cache \
  fs --scanners vuln --include-dev-deps --skip-dirs /src/docs/evidence --skip-dirs /src/web/node_modules \
  --skip-dirs /src/src/TaskSpace.Api/bin --skip-dirs /src/src/TaskSpace.Api/obj \
  --skip-dirs /src/tests/TaskSpace.Api.Tests/bin --skip-dirs /src/tests/TaskSpace.Api.Tests/obj \
  --format json /src > "$report_dir/source-sca.json"
# Persist the database metadata, which identifies the advisory snapshot used.
docker run --rm --mount "type=volume,src=$cache,dst=/cache" "$trivy" \
  --cache-dir /cache version --format json > "$report_dir/trivy-version.json"

# Resolve the release tag once and build against the digest recorded for this run.
runtime_ref=$(sed -n 's/^ARG RUNTIME_BASE=//p' Dockerfile)
docker pull --platform linux/amd64 "$runtime_ref"
runtime_digest=$(docker image inspect -f '{{index .RepoDigests 0}}' "$runtime_ref")
printf 'runtime_base=%s\n' "$runtime_digest" >> "$report_dir/run-info.txt"
docker build --platform linux/amd64 --no-cache --build-arg "RUNTIME_BASE=$runtime_digest" -t "$image" .
printf 'image_id=%s\n' "$(docker image inspect --format '{{.Id}}' "$image")" >> "$report_dir/run-info.txt"
docker image save --output "$scratch/image.tar" "$image"

docker run --rm --mount "type=bind,src=$scratch,dst=/scan,readonly" "$syft" \
  scan docker-archive:/scan/image.tar -o cyclonedx-json > "$report_dir/image.cdx.json"
docker run --rm --mount "type=bind,src=$scratch,dst=/scan,readonly" \
  --mount "type=volume,src=$cache,dst=/cache" "$trivy" --cache-dir /cache \
  image --input /scan/image.tar --scanners vuln --format json > "$report_dir/image-scan.json"
printf 'completed=yes\n' >> "$report_dir/run-info.txt"
printf 'S11 reports: %s\n' "$report_dir"
