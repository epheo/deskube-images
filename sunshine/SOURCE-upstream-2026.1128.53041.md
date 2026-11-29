> The record of upstream's own build, made 2026-11-29: what it fetched and linked, CUDA included.
> Our build starts from it; SOURCE.md is ours.
> The deps archive it names came before ours: `web-ui-npm/` held only the 18 bundled packages, where ours has `npm/`.

# Sunshine 2026.1128.53041: corresponding source

Sunshine is GPL-3.0-only.
This page maps the published binary RPMs to their source.
Assembled 2026-11-29 from the Copr build logs and the upstream repositories.

## Files

| File | What it is |
|---|---|
| `Sunshine-2026.1128.53041-1.src.rpm` | The SRPM Copr built from: `Sunshine.spec` and `tarball.tar.gz` (Sunshine source with its git submodules) |
| `Sunshine-2026.1128.53041-1.fc45.x86_64.rpm` | Binary for Fedora 45 |
| `Sunshine-2026.1128.53041-1.fc46.x86_64.rpm` | Binary for Fedora rawhide (fc46) |
| `Sunshine-2026.1128.53041-deps-source.tar.gz` | Source of the code the build fetched and built into the RPMs, one folder per dependency, `.git` removed |
| `SOURCE.md` | This file |
| `SHA256SUMS` | Checksums of the five files above |

## How the RPMs map to the source

Copr project: `lizardbyte/beta`.
Copr build id: `11402595`.
Chroots: `fedora-45-x86_64` (fc45 RPM) and `fedora-rawhide-x86_64` (fc46 RPM).
Both chroots built from the same spec and the same tarball.

| Item | Value |
|---|---|
| SRPM sha256 | `fc81d84d4eb1ee68fa505542006b980ce7df1e8ddb6c627685fc19d8b5e1c3d0` |
| fc45 RPM sha256 | `3a72d1900c3e2850e321e9e9e78e44f54bb348b17a60452c848022b13857116d` |
| fc46 RPM sha256 | `1908ae9780a429d92639b498362019758e20013c52012d53850c9dccd6ad9807` |
| `Sunshine.spec` sha256 | `35d0f1830b65cf27b3262313a4ef241cfa31041204d3de340ce239485bcead08` |
| `tarball.tar.gz` md5 | `4e75359dd932e7f49c610b35c25fcf16` |
| `tarball.tar.gz` sha256 | `b38f24b5b15e4a01be59c112cc558d9b86a216ba35e44ee97c373b6b9f359f7c` |
| Sunshine commit | `738edb646494753fed1a4e4155389ae8e6e11fba` (branch master) |

The spec sha256 equals the `Sunshine.spec` Copr kept for each chroot.
The tarball md5 equals the lookaside URL both build logs downloaded.
The RPM headers name per-chroot SRPMs (`...-1.fc45.src.rpm`, `...-1.fc46.src.rpm`); Copr rebuilds those in mock from the same spec and tarball and does not publish them.
The tarball carries Sunshine's own submodules: `third-party/lizardbyte-common` at `f9d91e1d29b7473f58e43acde4579da4e56c4abe` (with googletest and doxyconfig) and `third-party/dockle` at `13ef435901c2db762dc859a66272fe3460385c20`.

## What the build fetched

The SRPM is not self-contained.
CMake (CPM and FetchContent) downloads dependencies during `%build`.
The Copr build logs are the record; `package-lock.cmake` in the SRPM was cross-checked against them.
Both chroots fetched the same things at the same commits.

FFmpeg is not built from source here.
CMake downloads a prebuilt static FFmpeg from a LizardByte/build-deps release and links it in:

- URL: `https://github.com/LizardByte/build-deps/releases/download/v2026.1017.131201/Linux-x86_64-ffmpeg.tar.gz`
- sha256: `b2de5119cb0ab89cb6038acb75299b213f97a0c79d34557068add639511f8815` (GitHub asset digest, asset last updated 2026-10-17, before this build)
- Built by build-deps CI run `39035581261`, job `117405315758` (FFMPEG - Linux-x86_64), 2026-10-17, from build-deps commit `d0ac5ef4b7673a8d8d2b03981ab5226cbf25810c`.
- Linked into `sunshine`: libavcodec, libavutil, libswscale, libswresample, libcbs, x264, x265, SVT-AV1, dav1d, opus.
- Also used from it at compile time: Vulkan headers and NV codec headers.
- FFmpeg was configured with `--enable-gpl`; its configure reports "GPL version 2 or later".

The source of that archive is the `build-deps` folder (with all submodules its CI checked out) plus the folders its CMake fetched (`dav1d`, `opus`, `libva`, `nv-codec-headers-*`).
Version strings in the `sunshine` binary match the archive: SVT-AV1 `v4.2.0`, `libopus 1.6.1`, dav1d `1.5.4-0-g54706fc6`, FFmpeg libavcodec `63.1.102`.

## Dependencies in the deps archive

Each folder is the upstream tree at that commit, `.git` removed.
`DEPS.tsv` at the archive root repeats this table.

| Folder | Fetched by | Upstream | Ref | Commit or archive | License as stated in its tree |
|---|---|---|---|---|---|
| `moonlight-common-c` | Sunshine CPM | https://github.com/moonlight-stream/moonlight-common-c | master | `b4ee1cea3d19e13c0b37c26585e6b1ee174effcb` | GPL-3.0 (LICENSE.txt) |
| `moonlight-common-c/enet` | its submodule | https://github.com/cgutman/enet | - | `98dbb897ac4a7208038e0782cddedf89dcf0723a` | MIT (LICENSE) |
| `moonlight-common-c/nanors` | its submodule | https://github.com/sleepybishop/nanors | - | `a9b1636f9c98dbfdd0daeaf6982ccd24d1c30f29` | MIT (LICENSE) |
| `simple-web-server` | Sunshine CPM | https://github.com/LizardByte-infrastructure/Simple-Web-Server | master | `546895a93a29062bb178367b46c7afb72da9881e` | MIT (LICENSE) |
| `libdisplaydevice` | Sunshine CPM | https://github.com/LizardByte/libdisplaydevice | v2026.1008.124543 | `a2afc0430d44223c25a2ebc598000f78b338aa52` | MIT (LICENSE) |
| `tray` | Sunshine CPM | https://github.com/LizardByte/tray | v2026.1117.200659 | `c7b35bb6e3d32b5ce03ce9ef14c25cc178927b2e` | MIT (LICENSE) |
| `libvirtualhid` | Sunshine CPM | https://github.com/LizardByte/libvirtualhid | master | `dd8153df338c6fb399ea4a048fa97b4c536f12a0` | MIT for the kept files; SAL-1.0 files removed, see below |
| `libvirtualhid/third-party/lizardbyte-common` | its submodule | https://github.com/LizardByte/lizardbyte-common | - | `f9d91e1d29b7473f58e43acde4579da4e56c4abe` | MIT (LICENSE) |
| `glad` | Sunshine CPM; generator run at build time | https://github.com/Dav1dde/glad | v2.0.8 | `73db193f853e2ee079bf3ca8a64aa2eaf6459043` | MIT; bundled Khronos specs Apache-2.0 and MIT (LICENSE) |
| `wayland-protocols` | Sunshine CPM | https://github.com/LizardByte-infrastructure/wayland-protocols | 1.50 | `3eab2dccf4bfdd85c16d312a6c8c8fbc2a6e73a8` | MIT (COPYING) |
| `wlr-protocols` | Sunshine CPM | https://github.com/LizardByte-infrastructure/wlr-protocols | master | `1106a4a1c57562ddd438c547da4c0d6dc150d624` | MIT (copyright block in each XML) |
| `plasma-wayland-protocols` | Sunshine CPM | https://github.com/KDE/plasma-wayland-protocols | v1.23.0 | `c5ac4db818f4a575a6ccfe0065b73ecfaba6e93e` | LGPL-2.1-or-later (COPYING.LIB); per file SPDX, the two used XMLs are LGPL-2.1-or-later and MIT-CMU |
| `nlohmann-json-3.11.3` | FetchContent (libdisplaydevice, Sunshine) | https://github.com/nlohmann/json | v3.11.3 | `https://github.com/nlohmann/json/releases/download/v3.11.3/json.tar.xz`, kept as downloaded; md5 `c23a33f04786d85c29fda8d16b5f0efd` (the URL_HASH the build checks), sha256 `d6c65aca6b1ed68e7a182f4757257b107ae403032760ed6ef121c9d55e81757d` | MIT (LICENSE.MIT) |
| `build-deps` | source of the FFmpeg archive | https://github.com/LizardByte/build-deps | v2026.1017.131201 | `d0ac5ef4b7673a8d8d2b03981ab5226cbf25810c` | MIT (LICENSE); FFmpeg patches in `patches/` |
| `build-deps/third-party/FFmpeg/FFmpeg` | build-deps submodule | https://github.com/FFmpeg/FFmpeg | release/9.0 | `946fcce07b6dcd0331c8cc609192aeff5e1924f8` | LGPL-2.1-or-later; GPL-2.0-or-later as built (LICENSE.md) |
| `build-deps/third-party/FFmpeg/x264` | build-deps submodule | https://github.com/LizardByte-infrastructure/x264 | master | `b35605ace3ddf7c1a5d67a2eb553f034aef41d55` | GPL-2.0-or-later (COPYING) |
| `build-deps/third-party/FFmpeg/x265_git` | build-deps submodule | https://github.com/LizardByte-infrastructure/x265_git | stable | `1d117bed4747758b51bd2c124d738527e30392cb` | GPL-2.0-or-later (COPYING) |
| `build-deps/third-party/FFmpeg/SVT-AV1` | build-deps submodule | https://github.com/LizardByte-infrastructure/SVT-AV1 | master | `9292ec8e32bce26f781f277ec8739b53426c4300` | BSD-3-Clause-Clear (LICENSE.md), BSD-2-Clause parts (LICENSE-BSD2.md), PATENTS.md |
| `build-deps/third-party/FFmpeg/Vulkan-Headers` | build-deps submodule | https://github.com/KhronosGroup/Vulkan-Headers | main | `c46850864f4661461b0f6cb9922c058ffea4915e` | Apache-2.0 or MIT (LICENSE.md) |
| `build-deps/third-party/FFmpeg/Vulkan-Loader` | build-deps submodule | https://github.com/KhronosGroup/Vulkan-Loader | main | `f866657ff687a36d767cd7783bab800e31ebafaa` | Apache-2.0 (LICENSE.txt, LICENSES/) |
| `build-deps/third-party/FFmpeg/AMF` | build-deps submodule | https://github.com/GPUOpen-LibrariesAndSDKs/AMF | master | `57ee0cfb0e1a08d9041f77435653794c1b012be0` | MIT (LICENSE.txt); `Thirdparty/` removed, see below |
| `dav1d` | build-deps CPM | https://github.com/videolan/dav1d | 1.5.4 | `54706fc6bc0cdecab7e9593974a4039cc038fca7` | BSD-2-Clause (COPYING) |
| `opus` | build-deps CPM | https://github.com/xiph/opus | v1.6.1 | `22244de5a79bd1d6d623c32e72bf1954b56235be` | BSD-3-Clause (COPYING) |
| `libva` | build-deps CPM | https://github.com/intel/libva | 2.24.1 | `710eb465c6277ee2cac3e6948767b01eebe7e77a` | MIT (COPYING) |
| `nv-codec-headers-n11.0.10.3` | build-deps CPM | https://github.com/FFmpeg/nv-codec-headers | n11.0.10.3 | `625b3199e94db49e3bb0dc797fc4cffbf7115d81` | MIT (notice in each header) |
| `nv-codec-headers-n12.0.16.2` | build-deps CPM | https://github.com/FFmpeg/nv-codec-headers | n12.0.16.2 | `956b49b0d3a19465e8eb997b7e39c548ad9dd4b2` | MIT (notice in each header) |
| `nv-codec-headers-n13.0.19.1` | build-deps CPM | https://github.com/FFmpeg/nv-codec-headers | n13.0.19.1 | `88fee5c37318c991a8762d423530f91681e32e3a` | MIT (notice in each header) |
| `nv-codec-headers-n13.1.15.0` | build-deps CPM | https://github.com/FFmpeg/nv-codec-headers | n13.1.15.0 | `0a6fba9a2820628b8103464f4c8753ee05838baa` | MIT (notice in each header) |
| `web-ui-npm` | `npm ci` | https://registry.npmjs.org | `package-lock.json` in the SRPM | 18 registry tarballs, table below | MIT, ISC |

Submodule rules followed, per `package-lock.cmake`:

- moonlight-common-c: `GIT_SUBMODULES enet nanors`; the log shows both checkouts, no nested submodules.
- libdisplaydevice and tray: `submodule.active=:(exclude)third-party`; all their submodules sit under `third-party`, so none were checked out; the empty folders are kept.
- libvirtualhid: `GIT_SUBMODULES third-party/lizardbyte-common`, not recursive; lizardbyte-common's own submodules stay empty.
- build_deps: never cloned by this build (see "Log versus package-lock"); its submodules are included as its own CI checked them out (`submodules: recursive`, no nested submodules).

### Web UI npm packages

`npm ci` installed 260 packages from `package-lock.json` (in the SRPM).
These 18 are bundled into `/usr/share/sunshine/web/assets`, per `sunshine-esm-stats.json` in the RPM.
Each tarball is the registry file; its sha512 matches the lockfile `integrity`.
Registry tarballs are the published package, not always the upstream repository source.

| Package | Version | License | sha256 of tarball |
|---|---|---|---|
| @intlify/core-base | 11.4.24 | MIT | `727912563d376514568441d5b26d961d4a1f448abbf0fe3432003cd9383af8a2` |
| @intlify/message-compiler | 11.4.24 | MIT | `dcbf7f5a561a0734d8561a8792d49495522d1044048273cdf7469ae6674a2a91` |
| @intlify/shared | 11.4.24 | MIT | `a2b06e2895be9a135dd5168b9cfc2ae8a433d9a8c5fd5ef8098c827a2327e046` |
| @lucide/vue | 1.82.0 | ISC | `5d430786b21bc4838a5d388292ae55f34eb823e40dd21951fb12de096af2ca4b` |
| @popperjs/core | 2.11.8 | MIT | `8e09bdfa912035668e62cea61321bce27cbd011b85672055db25d271bd63af49` |
| @vue/compiler-core | 3.5.46 | MIT | `6e965b3b2f8552eb3ae08775b59ac57dff90444e672540ff731fdba09a0db23a` |
| @vue/compiler-dom | 3.5.46 | MIT | `9a4165447b5f4850869680cf0063fa14dee0451639bc1b5a285b421fff25bcb4` |
| @vue/reactivity | 3.5.46 | MIT | `cb54f94652182946e22aedd77a9aee94af589a3fc47f99ec3a00d51ca1120a8c` |
| @vue/runtime-core | 3.5.46 | MIT | `d62501ce8250ac8e49e70cd1a503ef02319e2b4fe71a6bb01296824ac900cc5c` |
| @vue/runtime-dom | 3.5.46 | MIT | `56d12062b272e6d9dc1ea6c721896963c4593caf719401456ce7334941415750` |
| @vue/shared | 3.5.46 | MIT | `783dd0a9d5b898d7960961168a7b033ab63136cf44c52613280d6bd5215100b5` |
| bootstrap | 5.3.9 | MIT | `06bdf78289c3c12ea99d40df84eedf6278c724c73eebf38f11f3a65b44ec8c94` |
| date-fns | 4.4.0 | MIT | `eb106d1e9276213d6144b221c103e4abb7d92186734f7505f5a3860427b41a06` |
| marked | 18.0.12 | MIT | `50f7134d0f110b3db6137ac269e6a45a79b3f8cf2b902c363f4c7dd5e2afece7` |
| vue | 3.5.46 | MIT | `2f8d8d22497e8151701e18ed3fe6a8134b9924f3b9601dd4783a82618caaf8d6` |
| vue-i18n | 11.4.24 | MIT | `b1273cfc817d475caedb4a9b13131754649b7a3ba14a8619ce07282f0635790b` |
| vue-router | 5.5.3 | MIT | `91735d4d171b61c603bd088db9c478b94d12398e3638fce9cce70eebe45e3040` |
| vue3-simple-icons | 16.10.0 | MIT | `448858b1c2b50ccb54531238a3b0fa4b0d864db9a71e704dac5d9336e8132e7a` |

## Removed from the deps archive

- `libvirtualhid`: 30 files under the LizardByte Source-Available License 1.0, which forbids redistribution.
- They are the Windows driver, the Windows and macOS brokers, and broker licensing headers, per `LICENSES/license-map.md`.
- None is compiled on Linux; the Linux build compiles only MIT files (`src/core/*.cpp`, `src/platform/license_unavailable.cpp`, `src/platform/linux/*.cpp`).
- The list is in `libvirtualhid/REMOVED-FILES.txt`.
- `build-deps/third-party/FFmpeg/AMF/Thirdparty/`: about 1.9 GB of prebuilt Windows FFmpeg binaries and vendored SDKs.
- build-deps uses only `amf/public/include` from AMF.
- Noted in `AMF/REMOVED-FILES.txt`.

## Left out: Windows and macOS only

Declared in `package-lock.cmake` but never fetched for Linux (absent from both logs):
nvapi, vigemclient (ViGEmClient), tpcircularbuffer, minhook.
libvirtualhid's own SDL3, imgui and nlohmann_json declarations (tools and tests only) were not fetched either.

## Log versus package-lock

The log wins where they differ.

- `build_deps` is declared as a git package with `submodule.active=third-party/FFmpeg/Vulkan-Headers`, but it was never cloned.
- The prebuilt FFmpeg archive already has `include/ffnvcodec/nvEncodeAPI.h`, so `cmake/dependencies/build_deps.cmake` is skipped on Linux.
- FFmpeg, the NV codec headers and the Vulkan headers all came from that archive.
- `Boost` (declared 1.92.0 by URL) was not downloaded; the system Fedora Boost 1.90.0 was found and linked statically.
- `vulkan_headers` was not fetched; headers came from the FFmpeg archive.
- libevdev was not downloaded; the system libevdev 1.14.0 is linked dynamically.
- libvirtualhid is not Windows only: on Linux it compiles 9 MIT files into `sunshine`.

## Statically linked or embedded, not in the deps archive

The RPMs contain code that neither the SRPM nor the deps archive covers:

- NVIDIA CUDA runtime, static (`libcudart_static` from `cuda_cudart` 13.5.37, with `cuda_culibos` 13.5.25).
- nvcc links the static CUDA runtime by default; strings such as `/cudart.shm.%08llx%08llx` are in both binaries.
- NVIDIA ships it under the CUDA EULA; no source exists.
- Boost 1.90.0 static libraries (filesystem, log, program_options, locale, plus header-only asio and property_tree).
- fc45 RPM: Fedora `boost-static-1.90.0-13.fc45`; fc46 RPM: Fedora `boost-static-1.90.0-15.fc46`.
- Source: the Fedora boost SRPMs of those releases; BSL-1.0.
- libgcc, static (`-static-libgcc`), from Fedora `gcc15-15.3.1-1.fc45`; covered by the GCC Runtime Library Exception.
- Device code compiled by nvcc from `src/platform/linux/cuda.cu` (in the SRPM) includes inline code from NVIDIA CUDA headers (`cuda_crt`, CUDA EULA).

Generated at build time, regenerable from the sources above:

- glad loaders (`glad_gl`, `glad_egl`) from the `glad` folder with `--reproducible`; glad used its bundled spec files, nothing remote.
- Wayland protocol code from the protocol folders, by Fedora `wayland-scanner`.
- `rgb2yuv.spv` from the SRPM shader, by Fedora `glslc`.
- The web UI bundle from the SRPM sources and the npm packages above.

Linked dynamically from Fedora, not part of this source (system libraries):
libcurl, miniupnpc, OpenSSL, libdrm, libcap, libevdev, libva, Vulkan loader, Wayland, GBM, X11, Xtst, GLib, PipeWire, PulseAudio, NUMA, Qt 6, libstdc++, glibc.

## Fetched only as build tools

None of these ends up in the RPMs.

- NVIDIA CUDA 13.5 redistributables from `developer.download.nvidia.com/compute/cuda/redist/`: `cuda_nvcc` 13.5.37, `libnvvm` 13.5.37, `cccl` 13.3.5.0.6, `cuda_crt` 13.5.37, `libnvptxcompiler` 13.5.37 (and `cuda_cudart`, `cuda_culibos` above).
- The spec's CUDA 13 path checks no checksums.
- nvm: `install.sh` from the `master` branch of https://github.com/nvm-sh/nvm, cloned at whatever master was; not pinned.
- Node.js v26.13.1 (`node-v26.13.1-linux-x64.tar.xz` from nodejs.org, checked by nvm against `SHASUMS256.txt`), npm 11.20.0.
- The remaining npm packages from `package-lock.json` (vite 8.3.8, rolldown 1.2.19, lightningcss 1.33.0, @vitejs/plugin-vue 6.0.11, @codecov/vite-plugin 2.0.1 and their dependencies).
- `uv python install 3.14`: CPython 3.14.10 (`cpython-3.14.10-linux-x86_64-gnu`, uv managed build).
- `uv sync --locked --only-group glad` (pins in `uv.lock` in the SRPM):
  - jinja2 3.1.6, wheel sha256 `85ece4451f492d0c13c5dd7c13a64681a86afae63a5f347908daf103ce6d2f67`
  - markupsafe 3.0.4, cp314 manylinux wheel sha256 `a8e9f292fcda89b324f2f5c91d13f1424a153e40fc2756f38ee23b15835ff300`
- Fedora packages from the chroot: gcc15 15.3.1-1.fc45, cmake 4.3.0-7.fc45 and 4.4.3-1.fc46, glslc 2026.2-3.fc45 and 2026.3-1.fc46, wayland-devel 1.26.0-3, uv 0.13.7 and 0.13.10.
- The build-deps CI toolchain: GitHub `ubuntu-22.04` runner image 20261012.322, gcc-12, nasm, meson 0.61.2, the runner's clang for `cuda_llvm`, Ubuntu dev packages.
- build-deps CI also ran `git fetch --tags` in SVT-AV1 and x265 for version strings.

## Not reproduced exactly

- libdisplaydevice and tray: CPM fetched them quietly; the logs give only the tags.
- Their commits come from resolving those tags on 2026-11-29; both are lightweight tags.
- simple_web_server and libvirtualhid: the logs give the requested full commit, not the checkout; a full SHA leaves no choice.
- libvirtualhid's lizardbyte-common commit comes from the gitlink at `dd8153d`; the log does not print it.
- The FFmpeg archive was downloaded without a hash check.
- Its bytes today match GitHub's digest, the asset has not changed since 2026-10-17, and the binary's codec version strings match it.
- build-deps' CPM packages were fetched by tag; its CI log shows the same commits as listed here.
- Rebuilding the FFmpeg archive bit for bit needs the same Ubuntu 22.04 toolchain; that is not source.

## Evidence

- Copr build logs: `https://download.copr.fedorainfracloud.org/results/lizardbyte/beta/fedora-45-x86_64/11402595-Sunshine/builder-live.log.gz` and the `fedora-rawhide-x86_64` one.
- Their sha256 as fetched on 2026-11-29: fc45 `1508b9cebd2b4cd2b96add41ef8c92c9d9f9bce5003f5400c8b33445dacca61f`, rawhide `c946160d089754cb191d9195b7ec15962f793d0e7f66b5c5cabc654362dc4535`.
- build-deps CI job log: https://github.com/LizardByte/build-deps/actions/runs/39035581261/job/117405315758 (GitHub expires job logs).

## Rebuild hints (untested)

- Build FFmpeg from `build-deps` with `-DBUILD_ALL=OFF -DBUILD_FFMPEG=ON`, pointing its CPM packages at the local folders with `-DCPM_<name>_SOURCE=<folder>`.
- Build Sunshine from the SRPM with `-DFFMPEG_PREPARED_BINARIES=<that install>/ffmpeg`.
- Point Sunshine's CPM packages at the local folders the same way, for example `-DCPM_moonlight-common-c_SOURCE=...`.
- Point nlohmann json at the extracted archive with `-DFETCHCONTENT_SOURCE_DIR_JSON=...`.
- `npm ci` still needs the other locked npm packages (build tools) from the registry; only the 18 bundled ones are here.
