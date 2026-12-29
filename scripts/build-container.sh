#!/usr/bin/env bash
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
image=${1:?Usage: scripts/build-container.sh IMAGE}
version=${IXWAY_BUILD_VERSION:-2026.12.2-local}
evidence=${CONTAINER_EVIDENCE_DIR:-"$root/tmp/container-evidence"}
mkdir -p "$evidence"
evidence=$(cd "$evidence" && pwd)
# Fixed check names let private builders report partial evidence on failure.
completed="$evidence/completed-checks"
: > "$completed"
passed() { printf '%s\n' "$1" >> "$completed"; }
python3 "$root/deploy/wolfi/build.py" --version "$version" "$image"
digest=$(docker image inspect --format '{{.Descriptor.Digest}}' "$image")
[[ "$digest" =~ ^sha256:[0-9a-f]{64}$ ]]
test "$(docker image inspect --format '{{index .Config.Labels "org.opencontainers.image.revision"}}' "$digest")" = "$(git -C "$root" rev-parse HEAD)"
test "$(docker image inspect --format '{{index .Config.Labels "org.opencontainers.image.version"}}' "$digest")" = "$version"
passed "native image and source labels"
bash "$root/scripts/qualify-container.sh" "$digest"
passed "packaged runtime, helper, logos, database, peers and shutdown"
# Save the attested OCI index, not a flattened filesystem or a mutable tag.
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
docker image save -o "$scratch/image.tar" "$digest"
python3 "$root/deploy/wolfi/verify_index.py" "$scratch/image.tar" "$digest" "${CONTAINER_PLATFORM:-linux/amd64}" "$evidence"
passed "SBOM and provenance"
# Reclaim the finished build's cache before Grype expands the image and
# downloads its DB. The image, its attestations and its digest stay.
# Run inside the disposable daemon, never against the runner's Docker store.
if [[ "${IXWAY_QUALIFICATION_DAEMON:-}" =~ ^ixway-qualification-daemon-[0-9]+-[0-9]+$ ]]; then
  docker --host "${IXWAY_PARENT_DOCKER_HOST:?}" exec "$IXWAY_QUALIFICATION_DAEMON" \
    docker --host unix:///var/run/docker.sock builder prune --all --force
fi
echo "Free space before the scan"
df -h "$root" "$scratch" || true
# Reviewed exceptions expire; an expired one fails here rather than lingering.
python3 "$root/deploy/wolfi/scan_exceptions.py" "$scratch/grype.yaml"
grype "oci-archive:$scratch/image.tar" --platform "${CONTAINER_PLATFORM:-linux/amd64}" \
  --config "$scratch/grype.yaml" --fail-on high -o "sarif=$evidence/vulnerabilities.sarif"
passed "Grype high threshold"
if [[ -n "${CONTAINER_OCI_ARCHIVE:-}" ]]; then
  mv "$scratch/image.tar" "$CONTAINER_OCI_ARCHIVE"
fi
printf '%s\n' "$digest" > "$evidence/index-digest"
