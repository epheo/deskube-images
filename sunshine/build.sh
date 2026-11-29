#!/usr/bin/env bash
# Builds Sunshine's RPMs with no CUDA from upstream's SRPM, and the
# source they come from, in containers.
# build.sh source <dir>               the SRPM, the deps archive, the spec
# build.sh rpm <dir> <release>...     the RPMs for those Fedora releases, checked
# CONTAINER_TOOL is podman and its options, as in the Makefile.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
read -ra C <<< "${CONTAINER_TOOL:-podman}"
STEP=${1:?usage: build.sh source|rpm <dir> [release...]}
OUT=$(mkdir -p "${2:?no output directory}" && cd "$2" && pwd)
shift 2
# label=disable: both volumes are the user's own, the repository read only.
RUN=("${C[@]}" run --rm --security-opt label=disable -v "$HERE:/src:ro" -v "$OUT:/out")

case $STEP in
source)
  "${C[@]}" build -q -t localhost/sunshine-tools --target tools -f "$HERE/Containerfile" "$HERE" > /dev/null
  "${RUN[@]}" localhost/sunshine-tools bash /src/source.sh /out
  ;;
rpm)
  [ $# -gt 0 ] || { echo "build.sh rpm: name the Fedora releases" >&2; exit 1; }
  ctx=$(mktemp -d)
  trap 'rm -rf "$ctx"' EXIT
  cp "$OUT/Sunshine.spec" "$ctx/"
  for rel in "$@"; do
    "${C[@]}" build -q -t "localhost/sunshine-builder:$rel" --target builder --build-arg "FEDORA=$rel" \
      -f "$HERE/Containerfile" "$ctx" > /dev/null
    # No network: what the build needs and Fedora lacks is in the SRPM,
    # or the build fails.
    "${RUN[@]}" --network=none "localhost/sunshine-builder:$rel" bash -c '
      set -euo pipefail
      rpmbuild --rebuild --define "_topdir /tmp/rpm" /out/Sunshine-*.src.rpm
      bash /src/check.sh /tmp/rpm/RPMS/x86_64/Sunshine-[0-9]*.rpm
      cp /tmp/rpm/RPMS/x86_64/Sunshine-[0-9]*.rpm /out/'
  done
  ;;
*)
  echo "build.sh: no step $STEP" >&2; exit 1
  ;;
esac
