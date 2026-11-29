#!/usr/bin/env bash
# Fails unless each Sunshine RPM given holds no NVIDIA CUDA runtime and
# still has the VAAPI and Vulkan encoders.
# check.sh <rpm>...
# Upstream's RPM, built with CUDA, fails it.
set -euo pipefail
fail=0
for rpm in "$@"; do
  tmp=$(mktemp -d)
  rpm2archive - < "$rpm" | tar -xzf - -C "$tmp" ./usr/bin/sunshine
  bin=$tmp/usr/bin/sunshine
  strings -a "$bin" > "$tmp/strings"
  readelf -dW "$bin" | sed -n 's/.*(NEEDED).*\[\(.*\)\]$/\1/p' > "$tmp/needed"
  readelf -SW "$bin" > "$tmp/sections"
  this=0
  bad() { echo "$rpm: $*" >&2; this=1; fail=1; }

  # nvcc's device code, and the static CUDA runtime it links by default.
  grep -qE '\.nv_fatbin|\.nvFatBinSegment' "$tmp/sections" && bad "holds nvcc device code (.nv_fatbin)"
  grep -iE 'cudart|culibos|__cudaRegisterFatBinary' "$tmp/strings" > "$tmp/cuda" || true
  [ -s "$tmp/cuda" ] && bad "holds the CUDA runtime, $(wc -l < "$tmp/cuda") strings, as:" && sed -n 's/^/  /p;3q' "$tmp/cuda" >&2
  grep -E '^lib(cuda|cudart|nvidia)' "$tmp/needed" > "$tmp/nvlinked" || true
  [ -s "$tmp/nvlinked" ] && bad "links NVIDIA's libraries:" && sed 's/^/  /' "$tmp/nvlinked" >&2
  # NvFBC capture, which Sunshine only builds with CUDA.
  grep -q 'libnvidia-fbc' "$tmp/strings" && bad "has the CUDA build's NvFBC capture"

  for enc in h264_vaapi hevc_vaapi av1_vaapi h264_vulkan hevc_vulkan av1_vulkan; do
    grep -qxF "$enc" "$tmp/strings" || bad "has no $enc encoder"
  done
  for lib in libva.so.2 libva-drm.so.2 libvulkan.so.1; do
    grep -qxF "$lib" "$tmp/needed" || bad "does not link $lib"
  done

  if [ "$this" = 0 ]; then
    echo "$rpm: no CUDA runtime, no nvcc code, no NVIDIA library linked; VAAPI and Vulkan encoders for H.264, HEVC, AV1"
    # FFmpeg's NVENC and CUDA loaders open the driver at run time, if at
    # all; they are FFmpeg's code, not NVIDIA's.
    echo "  named for dlopen, not linked: $(grep -xE 'lib(cuda|nvidia-[a-z]+|nvcuvid)\.so(\.[0-9]+)?' "$tmp/strings" | sort -u | tr '\n' ' ')"
  fi
  rm -rf "$tmp"
done
exit "$fail"
