#!/usr/bin/env bash
# Runs a command on this tree in a container with the oldest GNOME Shell and
# Ghostty the readme lists: the headless tests, unless told otherwise. The
# image is built the first time and whenever the Containerfile changes.
#
# Usage: test/container/run.sh [command...]
#
# RENDER_NODE is the GPU the shell inside draws with.
set -Eeuo pipefail

here=$(cd "$(dirname "$0")" && pwd)
root=$(git rev-parse --show-toplevel)
out=$root/build/container
image=localhost/droptty-test:$(sha256sum "$here/Containerfile" | cut -c1-12)
render=${RENDER_NODE:-/dev/dri/renderD128}

(($#)) || set -- make test/headless
[[ -c "$render" ]] || {
  printf 'container: no render node at %s\n' "$render" >&2
  exit 1
}
if ! podman image exists "$image"; then
  podman build --tag "$image" --file "$here/Containerfile" "$here"
  # What earlier versions of the Containerfile left, if anything, and unless
  # a run from another tree is using it.
  podman images --format '{{.Repository}}:{{.Tag}}' "${image%:*}" | grep -vxF "$image" | xargs -r podman rmi || true
fi
rm -rf "$out"
mkdir -p "$out"
# The cgroup namespace of the host: GNOME asks systemd for a scope for what
# it starts only when it finds itself in a unit of the user manager, and in
# a namespace of its own the shell sits in "/". The tests need no network.
exec podman run --rm --init --network=none --cgroupns=host --device "$render" \
  --volume /run/udev:/run/udev:ro --volume "$root:/src:ro" --volume "$out:/out" \
  "$image" /src/test/container/inside.sh "$@"
