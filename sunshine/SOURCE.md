# Sunshine with no CUDA: its source

Sunshine is GPL-3.0-only.
These RPMs are built from upstream's SRPM with CUDA off, in a container with no network.
Every byte of them has source here, or in Fedora.
Made by `sunshine/` of https://github.com/epheo/deskube-images.

## Why not upstream's RPMs

Upstream's Fedora RPMs link NVIDIA's CUDA runtime statically: `libcudart_static` and `culibos`.
NVIDIA ships them under the CUDA EULA, with no source.
For a GPL binary that holds them, no complete source can exist.
The record of upstream's build: `sunshine/SOURCE-upstream-2026.1128.53041.md` in the repository.

## Files

| File | What it is |
|---|---|
| `Sunshine-<version>-<release>.src.rpm` | The whole source; `rpmbuild --rebuild` of it needs no network |
| `Sunshine-<version>-<release>.fc45.x86_64.rpm` | Built from that SRPM on Fedora 45 |
| `Sunshine-<version>-<release>.fc46.x86_64.rpm` | Built from that SRPM on Fedora 46 |
| `Sunshine-<version>-deps-source.tar.gz` | The SRPM's Source1 alone |
| `spec.patch` | What changed in upstream's `Sunshine.spec` |
| `SOURCE.md` | This file |
| `SHA256SUMS` | Checksums of the files above |

The SRPM holds:

- `tarball.tar.gz`: upstream's, unchanged: Sunshine at its commit, with its submodules.
- `Sunshine.spec`: upstream's, with `spec.patch`.
- Source1, the deps archive: what upstream's build fetched, as source.
- Source2, `Linux-x86_64-ffmpeg.tar.gz`: build-deps' static FFmpeg, unchanged, which upstream links too.

## Where each comes from

`sunshine/pins` holds the sha256 of upstream's SRPM and of the FFmpeg archive.

- The SRPM: Copr `lizardbyte/beta`, build 11402595, the one upstream's Fedora RPMs come from.
- FFmpeg: the build-deps release that Sunshine's `package-lock.cmake` names.

The deps archive has one folder per row of `DEPS.tsv`, and a `README`:

- A git row: the tree at that commit, `.git` removed. Git checks every object against the commit.
- A submodule's commit must be the one its parent names.
- nlohmann json: the release archive as downloaded, checked by its sha256.
- `npm/`: the registry's archive of each package `npm ci` installs on x86_64, checked against the sha512 in `package-lock.json`.
- `REMOVED.tsv` lists what is left out, and why:
  - 30 files of libvirtualhid under LizardByte's Source-Available License, which forbids passing them on; Linux builds none of them.
  - AMF's `Thirdparty/`: 1.9 GB of prebuilt Windows binaries; build-deps takes only AMF's headers.

The archive and the SRPM come out byte for byte the same from the same pins: sorted, one mtime, gzip -n.

## FFmpeg

Sunshine links build-deps' static FFmpeg, as upstream does; it is not rebuilt here.
Rebuilding it bit for bit needs build-deps' Ubuntu 22.04 toolchain, which is not source.
Its source is `build-deps` and the folders after it in `DEPS.tsv`.
`source.sh` refuses the archive unless its `config.h` says:

- GPL version 2 or later;
- no `--enable-nonfree`, `--enable-libnpp`, `--enable-cuda-nvcc`, `--enable-cuda-sdk`;
- `CONFIG_NONFREE`, `CONFIG_CUDA_NVCC` and `CONFIG_CUDA_SDK` at 0.

It does enable `cuda`, `ffnvcodec`, `nvenc`, `cuvid` and `cuda_llvm`, all FFmpeg's own code:

- nv-codec-headers (MIT) only declare NVIDIA's driver API.
- FFmpeg opens the driver with dlopen at run time, if at all.
- `cuda_llvm` filters are built by clang into libavfilter, which Sunshine does not link.

## What spec.patch changes

- `SUNSHINE_ENABLE_CUDA=OFF`, and the functions that downloaded CUDA are gone.
- CPM and FetchContent take Source1's folders; any other fetch fails.
- FFmpeg comes from Source2.
- npm installs from Source1's archives, offline, with Fedora's Node.js.
  Upstream ran nvm's `install.sh` from its `master` branch, unpinned, and nvm's Node.js.
- glad's generator runs on Fedora's Python and Jinja2; upstream had uv download both.
- `appstreamcli validate --no-net`: upstream's fetched the metainfo's URLs.
- `%check` skips `DownloadFileTests`: its two tests download from httpbin.org.
- Release `1.deskube1`, and DeskuBe as publisher, as upstream asks of a modified build.

The rest is upstream's: gcc 15, Fedora's static Boost, Wayland, KMS, the portal, KWin, X11, VAAPI, the Vulkan encoder, the other tests.

## What it leaves out

CUDA, and what Sunshine builds on it:

- Zero-copy NVENC: the CUDA build hands the compositor's GPU buffers to NVENC through CUDA.
- NvFBC, an X11 capture.

An NVIDIA GPU still has two ways to encode:

- NVENC, each frame copied from the GPU to RAM and back: upstream's own fallback when CUDA is off.
  FFmpeg opens the driver's `libcuda.so.1` and `libnvidia-encode.so.1` for it at run time.
- FFmpeg's Vulkan encoder, on the driver's Vulkan video.

AMD and Intel lose nothing: VAAPI and Vulkan are as in upstream's build.

## Not in these files

Linked statically, source in Fedora's SRPMs of the build's release:

- Boost: `boost-static`, BSL-1.0.
- libgcc: `-static-libgcc`, under the GCC Runtime Library Exception.

Linked dynamically, from Fedora: libcurl, miniupnpc, OpenSSL, libdrm, libcap, libevdev, libva, the Vulkan loader, Wayland, GBM, X11, Xtst, GLib, PipeWire, PulseAudio, NUMA, Qt 6, libstdc++, glibc.

Build tools: Fedora's packages of the spec's BuildRequires.
Some npm packages are build tools with prebuilt native code (rolldown, lightningcss); none reaches the RPM.
The web UI bundles 18 of the npm packages; `sunshine-esm-stats.json` in the RPM names them.

## Rebuild

From the repository:

    make sunshine        # sunshine/out: the SRPM, the deps archive, RPMs for Fedora 45 and 46

From the release alone, on Fedora 45 or 46:

    sudo dnf builddep Sunshine-*.src.rpm
    rpmbuild --rebuild Sunshine-*.src.rpm

`sunshine/check.sh` fails an RPM whose `sunshine` holds nvcc code, the CUDA runtime or NvFBC, or lacks its VAAPI or Vulkan encoders.
Upstream's RPMs fail it.
