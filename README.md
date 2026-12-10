# DeskuBe images

Container desktops for [DeskuBe](https://github.com/epheo/deskube): a headless Wayland
compositor on the host GPU's render node, streamed by Sunshine to a
Moonlight client. No kernel, no VM. The operator only knows these
images by name; everything about building and proving them is here.

| Directory            | Image                                    | What                                              |
| -------------------- | ---------------------------------------- | ------------------------------------------------- |
| `base/`              | `ghcr.io/epheo/deskube-base`             | sway, Sunshine, the input shim, the clipboard agent; nothing a user can reach |
| `desktop/`           | `ghcr.io/epheo/deskube-desktop`          | base plus labwc and a panel, for the mouse: a terminal, Chromium, LibreOffice, Evolution |
| `agent-worker/`      | `ghcr.io/epheo/deskube-agent-worker`     | desktop plus toolchains, VSCodium and coding agents: the agents' desktop, not the person's |
| `vpx/`               | `ghcr.io/epheo/deskube-vpx`              | desktop plus Visual Pinball X; tables are the person's own |
| `vpx/`               | `ghcr.io/epheo/deskube-vpx-source`       | the source of that VPX in one archive, as its license asks |
| `steam/`             | `ghcr.io/epheo/deskube-steam`            | base plus Steam Big Picture in gamescope          |
| `brave/`             | `ghcr.io/epheo/deskube-brave`            | base plus Brave, alone on the output              |
| `alacritty/`         | `ghcr.io/epheo/deskube-alacritty`        | base plus Alacritty, alone on the output          |
| `evolution/`         | `ghcr.io/epheo/deskube-evolution`        | base plus Evolution, alone on the output          |
| `blender/`           | `ghcr.io/epheo/deskube-blender`          | base plus Blender, alone on the output            |
| `bench/`             | `ghcr.io/epheo/deskube-bench`            | base plus glmark2 looping fullscreen, a GPU load for tests |
| `bridge/`            | `ghcr.io/epheo/deskube-bridge`           | moonlight-web-stream beside a desktop: the stream in a browser |
| `bridge/`            | `ghcr.io/epheo/deskube-bridge-source`    | the source of that bridge in one archive, as its license asks |
| `moonlight-cli/`     | `ghcr.io/epheo/deskube-moonlight-cli`    | headless Moonlight that counts frames, for tests  |
| `hack/`              |                                          | run an image with podman, stream to it, drive it; what CI builds |

Rules: the newest Fedora release, not a pinned one; Wayland only, no
Xorg (Xwayland only inside gamescope); no file capabilities, no
privilege the pod does not need. `make help` lists the targets.
What comes from outside Fedora is pinned by sha256 per Fedora release
in `base/pins` and `steam/pins`: when `fedora:latest` moves on, the
build stops until the new release's lines are there.
`brave/pins` holds Brave's signing keys, for every Fedora release.
`vpx/pins` holds Visual Pinball X's Linux build and the commit of its tag, for every Fedora release.
`agent-worker/pins` holds VSCodium's signing key and the tools Fedora does not package, for every Fedora release.

CI builds and tests what a change touches; `hack/ci-plan.sh` says what:

- A pull request builds the images its diff touches, and pushes nothing.
- main pushes what changed since its last run that succeeded, tagged `main` and `sha-<first 7 characters of the commit>`.
- A tag `v<version>` builds and pushes every image, tagged `<version>` too.
- A change to `base/`, `hack/`, the Makefile or `.github/workflows/images.yaml` changes every image. Docs alone start no run.
- An image is rebuilt when its parent is: the image its Containerfile's `ARG BASE` names.
  With its parent unchanged, it builds on the parent's `main`.
- A test takes main's image of what the run did not build.

Each run also lints with `make lint`: shellcheck, hadolint, actionlint.
Each test runs when an image it uses changed, and main pushes nothing of a run that fails one:

- The desktop streams to moonlight-cli through `hack/e2e.sh`, on the CPU: the runner has no GPU.
- The desktop streams a moving picture through the bridge, `hack/bridge-e2e.sh`.
- Text goes in and out of the desktop's clipboard, `hack/clipboard-e2e.sh`.
- Brave must stop without nested user namespaces and say why, then start with them, `hack/needs-e2e.sh`.
- A second Brave window must be a tab a middle click on its title closes, and a restart must open one window, `hack/windows-e2e.sh`.
- Each image of one app streams its first app, `hack/e2e.sh` with `MIN_FPS=1`.
- An image with an `ARG BASE` and a `check.sh` of its own: CI runs that with `IMAGE` set to the image it built, nested user namespaces allowed.

Locally `make moonlight-cli` tags it `moonlight-cli`, the name the
tests run.

The GitHub release of a tag `v<version>` carries `classes.yaml`: one VdiClass per desktop image, each on the digest the tag pushed.
Each asks 2 CPUs and 4Gi, limits memory to 4Gi, and stops a desktop idle for 1h.
An admin applies it, or copies the classes they offer into git.
Steam's class asks no GPU: the admin adds theirs, by its device plugin's resource name.

Beside desktop, alacritty, blender and brave, `<image>-vm` runs the same image in a VM, for DeskuBe's VM desktops:

- It names the RuntimeClass `kata`, which staff label `vdi.desku.be/isolation: VM`.
  An admin whose VM RuntimeClass is named otherwise patches `placement.runtimeClassName`.
- It gives what DeskuBe asks of a VM: CPU and memory limits, the memory request at its limit, no `nestedSandboxes`, no GPU.
- 4 CPUs: Kata sizes the VM from the limits, and a 1080p stream took 2.1 CPUs; 2 would throttle the encoder.
- A VM desktop holds its whole 4Gi while it runs, plus the RuntimeClass's overhead.
- No `nestedSandboxes`: the VM gives sandboxes, and its `/proc` stays masked.
  desktop's Chromium sandbox starts in Kata so: `chromium-browser --headless=new --dump-dom about:blank`.
  Brave's too, `brave-browser --headless=new --dump-dom about:blank`, its renderers under seccomp.
  alacritty and blender build no sandbox.
  desktop's Evolution shows mail with no WebKit sandbox: a VM desktop keeps `/proc` masked, so bubblewrap fails and WebKit runs without it.
  An unmasked `/proc` in the VM, which DeskuBe does not give yet, would bring it back.

No VM class:

- agent-worker: its agents' command sandboxes fail, as `agent-worker/check.sh` shows: a VM desktop keeps `/proc` masked.
- evolution: it would show mail with no WebKit sandbox, as desktop's does: a VM desktop keeps `/proc` masked. Not run in a VM yet.
- steam: it needs a GPU, and none reaches a VM.
- vpx: not run in a VM yet.

    make desktop moonlight-cli       # desktop builds base first
    make lint                        # the linters CI runs, in containers
    hack/run.sh deskpod 48989        # rootless, only /dev/dri/renderD128 passed in
    RENDER=none hack/run.sh deskpod 48989   # no GPU: the CPU draws and encodes
    hack/e2e.sh deskpod 48989        # pair through the admin API, stream headless
    CODEC=av1 SIZE=2560x1440 hack/e2e.sh deskpod 48989
    make bridge                      # the web bridge
    hack/bridge-e2e.sh               # desktop and bridge in a pod, frames counted on its WebSocket
    hack/clipboard-e2e.sh            # text in and out of a desktop's clipboard, as the door moves it
    make apps && hack/needs-e2e.sh   # Brave stops without nested user namespaces, and says why
    hack/windows-e2e.sh              # a second window is a tab a middle click closes; a restart opens one

Sunshine web UI: https://<host>:48990, user admin, password in
`hack/.rendered/deskpod-sunshine-admin-password`. It answers private
addresses only; `DESKUBE_WEB_UI_ALLOWED` is `pc`, `lan` (the default)
or `wan`.

The session reads the admin password from the file
`DESKUBE_ADMIN_PASSWORD_FILE` names, so no environment holds it and
`podman inspect` does not show it. A named file it cannot read stops
the session. `DESKUBE_ADMIN_PASSWORD` is for older operators.

## Images of one app

`brave/`, `alacritty/`, `evolution/`, `blender/` and `bench/` each stream one app and nothing else.
Each app runs under `deskube-app`, from the base image:

- It outlives the stream, so the next client finds it as it was left.
- A later launch opens no second window.
- It comes back 2 s after it exits, or the client would watch black.
- Its last run's output is in `$XDG_RUNTIME_DIR/deskube-app.log`.

Its windows, from the base image's sway config:

- A lone window has the whole output, with no title.
- A second window opens as a tab: the titles of both show in a row on top.
- A middle click on a title closes that window.
  sway draws no close button, and the person's own browser takes Ctrl+W.
- Inside a window the middle button is the app's, for paste.

Brave's policies, in `/etc/brave/policies/managed/deskube.json`:

- `DefaultPopupsSetting` 2: a site cannot open a pop-up on its own, and a person cannot allow one.
  A pop-up opened by a click on the page still opens, as a window: a second tab, which a middle click on its title closes.
- `RestoreOnStartup` 5: Brave starts on a new tab page, after a restart too, whatever its settings say.
- `brave://policy` lists both; Brave's menu says the browser is managed.

`hack/windows-e2e.sh` runs Brave as an arbitrary UID in group 0, its home on a volume, with no GPU.
Its container keeps CAP_SYS_CHROOT, which podman's seccomp filter needs to let Brave's sandbox chroot. It checks:

- One window: no title.
- A second window: two tabs with titles. A middle click on the second's title leaves the first.
- Brave's settings say to continue where it left off, two windows are open, and the container is replaced on the same home: one window comes back.
- sway validates the base's config.
- The desktop starts on labwc: no config error shown, the panel and the background up, the output at 1920x1080 at 60 Hz through wlr-randr.
- Brave's and Chromium's policy files parse and hold the policies listed here, and each browser's binary names their directory.

Not run here: CI runs it. Its middle click comes from swaymsg, not from a mouse through the stream.

    make apps
    IMAGE=ghcr.io/epheo/deskube-brave:main hack/run.sh deskbrave 49089
    APP=Brave MIN_FPS=1 hack/e2e.sh deskbrave 49089

What each needs on a cluster:

- Brave: `spec.nestedSandboxes: true`, which the image declares, see What an image needs.
  Without user namespaces it aborts at start and the stream stays black.
  Its sandbox also chroots: a seccomp filter that refuses chroot aborts it the same way, with "Failed to receive hello message from zygote".
  It gets no `--no-sandbox` from this image.
- Evolution: nothing more.
  Without `nestedSandboxes` WebKit turns its own sandbox off, and HTML mail renders outside one.
  Account passwords go to a keyring in the home; `gcr-prompter` asks for its password.
- Alacritty: nothing more.
- Blender: nothing more.
  A GPU draws its viewport; without one llvmpipe does, on the CPU.
  Cycles renders on an AMD GPU through HIP, which needs `/dev/kfd` beside the render node.
  Fedora builds it with no CUDA or OptiX: on NVIDIA, Cycles renders on the CPU.
  Its auto saves go to `/tmp`, lost when the container restarts.
- glmark2: nothing more.

Frames delivered at 1920x1080 and 60 fps asked, 2026-11-09, Ryzen AI Max+ 395, Radeon 8060S, Fedora 45.
The last column is a podman seccomp filter that refuses nested user namespaces, as a plain pod does.

                GPU        no GPU     no nested sandboxes
    Alacritty   60.0 fps   28.3 fps   not run
    Brave       60.0 fps   27.1 fps   aborts at start
    Evolution   60.0 fps   29.0 fps   60.1 fps

Not run: an NVIDIA GPU, a cluster, and Brave with `nestedSandboxes`.

`blender/` is Fedora's Blender 5.3, on Wayland:

- It loads Wayland's client libraries at run time, and its package requires none: the image names them.
  Without them it falls back to X11, which is not here, and exits.
- No libdecor: Blender 5.3 draws its own decorations on GNOME alone, and asks any other compositor to draw them.
  sway's config draws none on a lone window.
- Its preferences, file browser and render windows name the main window their parent: sway floats them over it, with a title.
  A middle click on that title closes one.
- It runs on OpenGL: `--gpu-backend opengl` in its apps.json.
  Its Vulkan backend crashed at start in the shader compiler (SPIRV-Tools, through shaderc), on hetznet with no GPU, 2026-12-01; on OpenGL it stays up.
- Left out: its weak dependencies, 0.91 GB, 0.82 GB of it PROJ's map projection data.
- Left out: 2.36 GB of static archives from ROCm's compiler, which its required rocm-hip-devel brings. Nothing loads them at run time.

Size, from dnf's resolution of Blender 5.3.0-3 against Fedora 45 on 2026-12-01, not from a build.
Blender adds about 2.1 GB to the base's 1.36 GB:

    Blender                    0.30 GB
    ROCm, for Cycles on HIP    0.94 GB   with the perl and git its tools need
    other libraries            0.85 GB   OpenImageIO, OpenVDB, USD and Embree among them

Not run here, where no container runs: the build and a stream to it; CI runs both, on the CPU.
Its stream test counts frames, which a black output sends too.
`blender/check.sh`, which CI runs, starts it as apps.json says and needs it up 40 s later: no crash file, no restart, its window on the output.
Run on hetznet, no GPU: up on OpenGL.
Not run anywhere yet: a GPU, Blender's own windows in a stream, Cycles on HIP.

`bench/` runs glmark2-es2-wayland fullscreen with `--run-forever`, for counting frames under load.
Its picture never stops moving, so every frame asked is sent.
Two apps, one load each:

- `glmark2` draws its two heaviest scenes, terrain and refract, at the output's rate (`--swap-mode fifo`), like a game at vsync.
- `glmark2 uncapped` draws as fast as the GPU lets it: desktops on one GPU share all of its time.

The first app a desktop launches keeps the output until the pod restarts: deskube-app's lock turns the other away.
Its per-scene FPS lines also go to PID 1's stdout, so they are in the pod's log:

    oc logs <pod> | grep 'FPS:'

Result 2026-11-27, same machine, 1920x1080 at 60 fps asked, H.264.
Uncapped ran its first 12 scenes.
Busy is glmark2's share of the GPU's gfx engine, from `drm-engine-gfx` in its fdinfo.

                               stream                 glmark2
    GPU, glmark2               60.0 fps for 64.7 s    62 to 63 FPS per scene, busy 4.2 to 6.0 %, 114 to 216 MiB
    GPU, glmark2 uncapped      60.0 fps for 124.7 s   30216 to 47577 FPS per scene, busy 51 to 94 %, 48 to 64 MiB
    no GPU, glmark2 uncapped   59.8 fps for 64.3 s    llvmpipe, 440 to 828 FPS per scene

MiB is glmark2's VRAM and GTT.

## What an image needs

An image names the operator's spec fields it needs true, comma separated, twice:

    ENV DESKUBE_NEEDS=nestedSandboxes
    LABEL vdi.desku.be/needs=$DESKUBE_NEEDS

- desk-session reads the variable; whoever inspects the image reads the label.
- `desktop/`, `brave/`, `steam/` and `agent-worker/` declare `nestedSandboxes`: Chromium's and Brave's sandboxes, Steam's runtime containers and the agents' bubblewrap build user namespaces.
- Evolution, Alacritty, glmark2 and Blender need nothing.

desk-session checks each need before it starts anything:

- `nestedSandboxes`: `unshare -U true` succeeds.
- Unmet, it logs a line, writes `unmet-needs: <fields>` to `/dev/termination-log`, and exits 1.
  That is the file the kubelet reads as the container's termination message.
  The operator reports it in the desktop's status: `status.unmetNeeds`, and PodReady False, `ImageNeedsUnmet`.
- A name it does not know it logs and ignores: a later base may check it.
- An image that names nothing starts as before.

Neither the operator nor a door reads the image: that takes pull secrets and a way out to the registry.
So the report comes once the desktop has started and stopped, not before.

`hack/needs-e2e.sh` runs an image that needs `nestedSandboxes` as an arbitrary UID in group 0, twice:

- Without nested user namespaces: a seccomp filter makes `unshare` fail with ENOSYS, as CRI-O's default filter did on OpenShift.
  It must stop within 30 s, not 0, with `unmet-needs: nestedSandboxes` in the file mounted at `/dev/termination-log`.
- With them: podman's own filter. Sunshine must answer, and the file stay empty.

Result 2026-11-30, podman 6.2.1, Fedora 45: the session of this change over Brave of main, `DESKUBE_NEEDS` and the label added.
Run as root with a tmpfs home: the sandbox it ran in maps one UID.

    without   exited 1 at once, termination message "unmet-needs: nestedSandboxes"
    with      Sunshine answered, no termination message

- The session of main under the same image: still running after 30 s, the test fails.
- An image that declares nothing, under the filter: Sunshine answered.
- `DESKUBE_NEEDS=futureThing,nestedSandboxes`, under the filter: futureThing logged, the message names nestedSandboxes alone.

Not run here: the arbitrary UID, the full build of brave and steam; CI runs both.

## The base image

With the host's render node it draws and encodes on the GPU (wlroots
capture, VAAPI). Without one it does both on the CPU (screen cast
portal, libx264). It takes the first render node it is given, so a
device plugin's GPU need not be renderD128. On an NVIDIA GPU, whose
driver the node hands in through CDI, it renders with GLES2 on NVIDIA's
EGL and Vulkan, not Mesa's, and encodes with NVENC; not yet run on an
NVIDIA GPU, see the operator's `docs/gpu-nvidia.md`. Its sway config
puts nothing on the output: no bar, no terminal, no keys, a black
background. An image that puts one app on it leaves a user nothing to
reach but that app, and the stream is black until the app draws. Its
one binding is a middle click on a title, which closes that window; see
Images of one app. The
base is 1.36 GB: Mesa with LLVM 0.42 GB, Sunshine with Qt 0.1 GB; sway
and swaybg are 4 MiB.

The session runs sway unless the image names labwc in
`DESKUBE_COMPOSITOR`, as the desktop image does; another value is
logged, and sway runs.

Result 2026-10-05, Ryzen AI Max+ 395, Radeon 8060S, Fedora 44:

- Sunshine finds h264_vaapi, hevc_vaapi, av1_vaapi from an unprivileged
  container; all three streamed 1080p60 to the headless client.
- Rendering is on the GPU: radeonsi for GL (glmark2 46499), RADV for Vulkan.
- The headless output takes any mode, so `deskube-resize`, run as a
  Sunshine prep command, sets exactly the size and refresh rate the
  client asked for and resets to 1920x1080 at 60 Hz afterwards. Tested
  at 1280x720@60, 2560x1440@120, and 3024x1964@60. No fixed list as on
  virtio-gpu. Like any prep command it runs when the app launches, not
  when a client resumes it.
- Six desktops at once, each with a Vulkan cube and a 1080p60 hardware
  encoded stream: GPU 16 %, load average 0.6.

Frames delivered, counted by the client (`hack/e2e.sh`; the first
packet alone proved nothing, as the CPU path showed), 2026-10-05 with a
moving picture:

    GPU      1920x1080  60 fps  H.264   60.0 fps
    GPU      2560x1440 120 fps  HEVC   120.1 fps
    GPU      1920x1080  60 fps  AV1     60.0 fps
    no GPU   1920x1080  60 fps  H.264   59.9 fps   as UID 12345, no capabilities

Sunshine's own frame processing time, capture to encoded packet, with a
Vulkan cube rendering in the desktop (`DESKUBE_LOG_LEVEL=debug`):

    1920x1080  60 fps  H.264   avg 2.2 ms   max 6.3 ms
    2560x1440 120 fps  HEVC    avg 3.4 ms   max 13.1 ms   GPU 11 %

The software encoder in a VM desktop took about 15 ms per frame.

What bit:

- Fedora's sway and Sunshine binaries carry file capabilities. An
  unprivileged container cannot hold them and exec fails with
  "Operation not permitted". The image strips them.
- Fedora's Mesa has no H.264 or HEVC in VAAPI. The image takes
  mesa-va-drivers-freeworld from RPM Fusion.
- Sunshine's web UI rejects writes, the PIN form included, from any
  origin but localhost. The session script lists the desktop's own
  addresses in `csrf_allowed_origins`; `DESKUBE_WEB_ORIGINS` adds more.
- Sunshine's wlr capture only takes GPU buffers. On a compositor that
  draws on the CPU it restarted the capture on every frame, delivered
  one frame in twenty seconds, and wrote a megabyte of log a minute.
  Without a render node the session uses `capture = portal` with
  xdg-desktop-portal-wlr, which hands over plain memory.
- The portal is started by the session bus, which came up before the
  compositor: `dbus-update-activation-environment` passes it the socket.
- Sunshine hung on the portal path twice: once at the end of a session
  (it then kills itself after ten seconds), once at start before it
  opened its port. Neither came back in a dozen later sessions. The
  session script therefore supervises Sunshine: the compositor is the
  session, Sunshine is restarted, and the desktop's programs stay.
- RPM Fusion's Mesa codecs must match Fedora's Mesa. On rawhide they
  often lag and the build fails, so the images follow the newest
  release instead.
- Without a reaping PID 1 the desktop collects zombies; the image runs
  tini.
- Sunshine reports busy while an app runs, not while a client watches
  it, and Moonlight leaves the app running when the user closes it: a
  desktop stayed busy for weeks and the operator's idle timeout never
  came. The session reads clients come and go in Sunshine's log and
  closes the app through the admin API once none was connected for
  `DESKUBE_DISCONNECT_GRACE` seconds (300; 0 keeps it).
  `QUIT=0 hack/e2e.sh` disconnects without quitting.
- tini passes SIGTERM to its child alone. That was dbus-run-session,
  which dies on it and passes nothing on, so a stopped pod killed its
  apps without asking. The session script starts the bus itself and,
  on SIGTERM, stops the apps and Sunshine first, then the compositor,
  audio and bus, within the pod's 10 seconds.

## Sunshine

`sunshine/` builds Sunshine's RPMs for Fedora 45 and 46 ourselves, from upstream's SRPM with CUDA off.
`base/pins` still names upstream's RPMs.
It moves to our release once the build is proven on NVIDIA desktops.

Why our own build:

- Upstream's Fedora RPMs link NVIDIA's CUDA runtime statically, `libcudart_static` and `culibos`.
- NVIDIA ships those under its CUDA EULA, with no source.
- Sunshine is GPL-3.0-only: for those RPMs no complete source can exist.
- Built with CUDA off, every byte of the binary has source we publish, or Fedora does.

What it leaves out: CUDA, and what Sunshine builds on it.

- Zero-copy NVENC: the CUDA build hands the compositor's GPU buffers to NVENC through CUDA.
- NvFBC, an X11 capture.

So an NVIDIA desktop has two ways to encode; the first ran on an RTX 3080, below:

- NVENC, each frame copied from the GPU to RAM and back: upstream's own fallback when CUDA is off.
  Sunshine logs "Falling back to GPU -> RAM -> GPU for NVENC".
  FFmpeg opens the driver's `libcuda.so.1` and `libnvidia-encode.so.1` for it at run time; nothing of NVIDIA's is linked.
  desk-session asks for `nvenc` on an NVIDIA node, so this is the path it takes.
- FFmpeg's Vulkan encoder on the driver's Vulkan video, which takes the buffers as they are: `DESKUBE_ENCODER=vulkan`.

AMD and Intel lose nothing: VAAPI and the Vulkan encoder are as upstream builds them.

How it builds:

- `pins`: upstream's SRPM, from the Copr build its RPMs come from, and build-deps' static FFmpeg, which upstream links; each by sha256.
- `spec.patch`: CUDA off, and no network: what upstream's build fetched comes from the SRPM.
- `DEPS.tsv`: what upstream's build fetched, each at a commit or as an archive with its sha256; npm's packages by the sha512 in `package-lock.json`.
- `REMOVED.tsv`: what the source leaves out, and why.
- `source.sh`: fetches all that and checks every commit and checksum.
  It refuses an FFmpeg built with nonfree code, nvcc or the CUDA SDK.
  It writes the deps archive and our SRPM, byte for byte the same on each run.
- `build.sh`: `source.sh` in a container; then per Fedora release a build root of the spec's BuildRequires, and `rpmbuild --rebuild` with no network.
- `check.sh`: fails an RPM whose `sunshine` holds nvcc code, the CUDA runtime or NvFBC, or lacks the VAAPI and Vulkan encoders.
  Upstream's RPMs fail it.

    make sunshine                       # sunshine/out: the SRPM, the deps archive, RPMs for 45 and 46
    make sunshine SUNSHINE_FEDORA=45    # one release
    sunshine/check.sh <rpm>             # binutils and rpm2archive

Where the source is: `sunshine/SOURCE.md` says what each file holds and where it comes from.
The SRPM alone is the whole source: `rpmbuild --rebuild` of it needs Fedora's packages and no network.

CI, `.github/workflows/sunshine.yaml`, runs on pull requests and on main when `sunshine/` changes:

- It builds the source once, then the RPMs for Fedora 45 and 46, each through `check.sh`.
- It keeps them 14 days as the run's artifacts `sunshine-source`, `sunshine-fc45` and `sunshine-fc46`.
- Its publish job makes a GitHub release of this repository: the RPMs, the SRPM, `spec.patch`, the deps archive, `SOURCE.md`, `SHA256SUMS`.
- That job is off. Two steps turn it on and use it:
  the repository variable `SUNSHINE_PUBLISH` set to `true`,
  then a tag `sunshine-v<version>-<release>` that names the SRPM's, such as `sunshine-v2026.1128.53041-1.deskube1`.

Result 2026-11-29, Ryzen AI Max+ 395, 32 threads, rootless podman, storage on tmpfs:

- `build.sh source`: about 70 s. The deps archive is 94 MB, the SRPM 263 MB.
  A second run gave both the same sha256.
- `build.sh rpm`: under 4 min per release, its build root included, with no network.
  991 tests passed on Fedora 45 and on 46; `check.sh` passed both RPMs.
- Upstream's fc45 and fc46 RPMs fail `check.sh`: nvcc code, 3458 strings of the CUDA runtime, NvFBC.
- Against upstream's fc45 RPM: the same files, the same libraries linked less `ld-linux`, `sunshine` 58.9 MB instead of 60.2 MB.

Our fc45 RPM over the desktop image of main, Radeon 8060S, a Vulkan cube turning, 1920x1080 at 60 fps asked:

    VAAPI    H.264   60.0 fps over 20 s
    VAAPI    HEVC    60.0 fps over 20 s
    VAAPI    AV1     60.0 fps over 20 s

- `encoder = vulkan` found no encoder: Fedora's RADV encodes AV1 only, and Sunshine wants H.264 of every encoder. It fell back to VAAPI.
- It tried NVENC on the way, logged the RAM fallback, and found no `libcuda.so.1`.

On da2's RTX 3080, MicroShift, 2026-11-30: the bench image of this branch, three desktops sharing the GPU, 1920x1080 at 60 fps asked, H.264.
Frames counted by a Moonlight client on the LAN; GPU and encoder from nvidia-smi.
Against the same runs with upstream's CUDA build, 2026-11-29:

                                     no CUDA, RAM copy          upstream, CUDA
    two glmark2 at vsync             60.0, 60.0 fps             60.0, 60.0 fps
                                     GPU 20-27 %, enc 21-28 %   GPU 11-24 %, enc 19-26 %
    plus one glmark2 uncapped        59.8, 59.9, 60.0 fps       60.0, 60.0, 60.0 fps
                                     GPU 82-87 %, enc 31-34 %   GPU 78-85 %, enc 30-33 %

- Sunshine logged the RAM fallback and created `h264_nvenc` and `hevc_nvenc`; AV1 is not on the 3080.
- Not measured: the CPU the copy costs, two copies of each frame across PCIe.
  Three 1080p60 streams are where it would show; measure it once the node has a metrics path.

Not run: CI, the Vulkan encoder on NVIDIA.

## Input

Sunshine injects through uinput, and uinput devices are global to the
kernel: created from a container they land on the node, where the
console session consumes them and the headless compositor never sees
them. `base/shim` is a preload library that answers Sunshine's
uinput calls itself and replays the events into the compositor, sway
or labwc, over the Wayland virtual pointer and virtual keyboard protocols. No device, no
privilege, no rule on the node, and input cannot leave its session.

    podman exec -e XDG_RUNTIME_DIR=/tmp/run-1000 -e WAYLAND_DISPLAY=wayland-0 \
      -e LD_PRELOAD=/usr/lib64/libdeskube-uinput.so deskpod \
      /usr/libexec/deskube-uinput-test 'touch /tmp/deskube-typed'

drives it the way Sunshine's backend does. The desktop's labwc takes
`wayland-0`; sway, in the other images, `wayland-1`. Keyboard, relative and
absolute mouse, wheel. `LAYOUT=fr hack/run.sh` picks the keymap; an
unknown one falls back to us. Touch and pen are refused, Sunshine
reports them as unsupported. Gamepads: see `steam/README.md`.

`hack/ptr` is the same idea as a command: a virtual pointer and
keyboard for driving a desktop from inside it during tests
(`hack/ptr/build.sh`, then `podman cp hack/ptr/ptr <name>:/tmp/ptr`).
Games poll their keys, so it holds them.

## The desktop image

An office desktop, driven by the mouse.
It runs labwc, a wlroots compositor like sway, with floating windows.

- Each window has a title bar: drag it to move the window, use its buttons to minimize, maximize or close it.
- Drag a window's edge to resize it.
- The panel at the bottom holds Apps, a button per open window, and the clock.
- Apps opens the menu: Terminal (foot), Chromium, LibreOffice Writer, Calc and Impress, Evolution.
- A right click on the desktop opens the same apps, and Windows, which lists the open ones.
- A click on a window's button in the panel raises it, or minimizes it when it is in front.
- A middle click on a window's button, or on its title, closes it.
- A right click on a title opens the window's menu: minimize, maximize, always on top, close.

No key needs Super: in a browser tab, outside fullscreen, the person's own system takes it.
These keys work when the client passes them on:

    Alt+Tab      next window       Alt+Shift+Tab   previous window
    Alt+F4       close it          Alt+Space       its menu

The session lasts as long as the pod: the compositor is the session.

How it runs:

- The image sets `DESKUBE_COMPOSITOR=labwc`, and `desk-session` starts labwc on `/etc/deskube/labwc`, whatever the home holds.
- labwc's `autostart` starts the background, swaybg, and the panel, waybar, from `/etc/deskube/waybar`.
- labwc keeps no output config: the session sets 1920x1080 at 60 Hz with `deskube-resize reset`, and `deskube-resize` sets each client's mode through wlr-randr.
- labwc offers the protocols the session uses with sway: wlr screencopy for Sunshine's capture on a GPU, the screen cast portal through xdg-desktop-portal-wlr without one, virtual pointer and keyboard for the shim, data control for the clipboard agent.
  Read in labwc 0.20.2's source, as Fedora 45 ships it; CI streams through it on the CPU.
- `hack/e2e.sh` checks the shim's devices with wayland-info: labwc lists no devices, and its seat has a pointer and a keyboard only while the shim's are attached.

LibreOffice draws with GTK 3 on Wayland.
Fedora's LibreOffice requires Java, so the image carries it.
Evolution keeps account passwords in a keyring in the home; `gcr-prompter` asks for its password.

Size, by the installed sizes dnf gives for Fedora 45 against the sway desktop, not measured on a built image: 1.2 GB more.
Most of it: LibreOffice 0.4 GB, the Java it requires 0.24 GB, the two WebKitGTK Evolution's data server requires 0.25 GB.

Not run: any of it here, where no container runs; CI builds the image and runs the tests above.
Not run anywhere yet: a GPU on labwc, a mouse through the stream, LibreOffice and Evolution in a stream, a cluster.

Chromium runs on Wayland, with no first run page and no keyring; its
sandbox needs user namespaces, which podman allows and the operator's
`nestedSandboxes` provides. Result on sway, 2026-10-06: 60.1 fps at
1920x1080, Chromium and a terminal side by side.
Its policy, in `/etc/chromium/policies/managed/deskube.json`, is
`DefaultPopupsSetting` 2, as Brave's in the brave image: no pop-up a
site opens on its own. What Chromium opens at start stays the person's
choice, since the person starts it.

Chromium crashes at start when the compositor's seat has no active
keyboard: it then gets `modifiers` without a `keymap` and dereferences
a null state. That happens when the keyboard it last saw was destroyed
while others remain; with the shim alone it cannot, since one keyboard
gone removes the capability. Test tools that bring their own keyboard
must keep it alive past the app's start (`hack/ptr`'s linger).

## The agent desktop

`agent-worker/` is the desktop image plus what coding agents work with.
Agents work in it; a person watches through the stream, or takes the keyboard and mouse.

An agent here reads and writes whatever the desktop's user can: the home, the keys and tokens in it, the clipboard, every window.
So the desktop is the agent's, not the person's.
Sign in here only to what the agent may use.

It adds, to all the desktop holds:

- Builds: rustup, Go, Python with pip and uv, Node.js with npm, clang, LLVM, gcc, cmake, ninja, ccache, make, patch, protoc.
- Headers and compat libs: OpenSSL, libelf, libusb, zlib, libxcrypt-compat.
- Editors and shells: VSCodium, vim, tmux, Alacritty, bash-completion.
- Everyday tools: git, gh, ripgrep, jq, yq, htop, wget, ssh, rsync, gnupg, tree, file, lsof, the archivers.
- Network: dig, openssl, iperf3, psql, tshark.
  tshark reads capture files and captures nothing: a pod has no CAP_NET_RAW.
- Clusters: oc and its kubectl, helm, skopeo.
- Secrets: age, sops.
- Documents: pandoc, GraphicsMagick, asciinema.
- bubblewrap and socat: agents run their commands in sandboxes built on them.
- OpenCode and Claude Code.

The panel's Apps menu and the right click on the desktop list VSCodium and Alacritty first, then the desktop's apps.
The build adds them to the desktop's two menus, and stops when either has changed shape.

From outside Fedora, each by sha256 in `agent-worker/pins`:

- VSCodium's signing key, which checks its repository's metadata and every package.
- sops 3.13.3: the sha256 its release's checksums file lists.
- oc 5.0.1 and the kubectl of the same archive: the sha256 the mirror's `sha256sum.txt` lists.
- OpenCode 2.4.3, MIT: the sha256 GitHub lists for the release asset.
  Its license, from the tag's commit, is in `/usr/share/licenses/opencode`.
- Claude Code 2.1.330, as Anthropic publishes it: the sha256 Anthropic's manifest for that version lists for linux-x64.
  The manifest is signed with Anthropic's release key.

The coding agents sit in `/usr/local/bin`, outside the home: they work offline and on the first start.
How each stays current:

- OpenCode: `opencode upgrade --method curl` once puts a copy in `~/.opencode/bin`; `opencode upgrade` then updates that copy.
  Without `--method` it stops: no package manager it knows installed the image's copy.
- Claude Code: `claude install latest` once puts a copy in `~/.local/bin`, which then updates itself.

Claude Code is preinstalled, unmodified: the image adds no settings, key or token, and leaves every way to sign in as it is.
Each person signs in with their own Claude account or Anthropic API key, and their use is billed to them.
Anthropic's terms for it: https://code.claude.com/docs/en/legal-and-compliance

The home is a volume; what a person or an agent installs goes there:

- PATH puts `~/.local/bin`, `~/.opencode/bin`, `~/.cargo/bin` and `~/go/bin` before the image's directories: a copy in the home wins.
- `rustup-init -y` puts Rust in `~/.rustup` and `~/.cargo`.
- `npm -g` installs under `~/.local`; so does pip, as this user.
- `go install` puts commands in `~/go/bin`.
- Nothing installs with dnf: the desktop's user is not root.

What it leaves out:

- The arm-none-eabi toolchain: 2.0 GB, left out for size.
  Arm's own release archive unpacks into the home and runs from there.
- qemu and libvirt: a pod has no `/dev/kvm`.
- bpftool and freeipmi: they need privileges a pod does not have.
- waypipe: the stream is the display.
- podman and buildah: nothing here shows them running in a pod with no privilege, one UID and vfs storage, and no CI check proves it.
- kind: its nodes are containers, and nothing here runs one.
- gcloud: one cloud's CLI; a person who needs it installs it in the home.
- geoipupdate: it needs a MaxMind account.
- Wrappers that run commands on the host: a pod has no host to reach.
- A git identity: each person sets their own.
- A second user for the agents: a pod runs one UID with no privilege to switch, so the pod is the boundary.

What it needs on a cluster:

- `spec.nestedSandboxes: true`, which the image declares, see What an image needs.
  The agents' sandboxes, Chromium's and VSCodium's all build user namespaces.
  bubblewrap also mounts its own `/proc`, which needs the pod's unmasked; nestedSandboxes gives both.
  Without it the session stops at start, with `unmet-needs: nestedSandboxes`.
- A home big enough for toolchains and caches: Rust toolchains and the caches of cargo, Go, npm, uv and ccache all go there.
  How big is not measured.
- `classes.yaml` gives it 2 CPUs and 4Gi, as every desktop: size its class for what its agents build.

Size, from each package's installed size and each download, over a desktop with LibreOffice and Evolution; not from a build:

    VSCodium                    0.63 GB
    gcc, clang, LLVM            0.62 GB
    Claude Code                 0.38 GB
    OpenCode                    0.28 GB
    pandoc                      0.22 GB
    Go                          0.20 GB
    Node.js                     0.18 GB
    oc and kubectl              0.14 GB
    in all                      3.4 GB

`agent-worker/check.sh` runs the image as a pod with `nestedSandboxes` runs it: an arbitrary UID in group 0, no capability, podman's seccomp filter, `/proc` unmasked.
It checks:

- bubblewrap builds a sandbox with its own user, PID and network namespaces and its own `/proc`.
- codium, oc, kubectl, sops, opencode and claude start and print their version.
- No file under `/usr` has file capabilities, and nothing under `/usr/share/codium` is setuid.
- The session starts: labwc, its panel and both menus, and neither reports a config error.

    make agent-worker                # builds base and desktop first
    IMAGE=ghcr.io/epheo/deskube-agent-worker:main agent-worker/check.sh

Not run: the build, the image, `check.sh`, VSCodium on Wayland, an agent's sandbox in a pod, `opencode upgrade` and `claude install` from the image's copies, a cluster.

## The web bridge

`bridge/` is [moonlight-web-stream](https://github.com/MrCreativ3001/moonlight-web-stream) 3.0.2.
It pairs with Sunshine as Moonlight does and serves the stream to a browser.
It runs in the desktop's pod and reaches Sunshine on localhost: no Sunshine port leaves the pod.

The image is upstream's release archive, unmodified: a static binary and its web client on an empty image, 38 MB.
`bridge/pins` holds the archive's sha256 and the commit upstream's tag must name.
The build stops when the tag names another commit, or none.
It is not built from source: nothing is patched, and upstream publishes a digest per release asset.

moonlight-web-stream is GPL-3.0-or-later, so its source goes where the image goes.
`ghcr.io/epheo/deskube-bridge-source`, under the same tag, holds one archive of 69 MB:

- upstream at the pinned commit;
- moonlight-common-rust at the commit upstream names, with its submodules: the protocol crate, and the source of the web client's WebAssembly;
- the Rust crates of both lock files, as `cargo vendor` lays them out, and cargo resolves both offline from them;
- the npm packages of `package-lock.json`, each checked against its sha512 there.

CI builds both images in one job and pushes the source first: a failed push leaves no bridge without it.
In the bridge image, `/usr/share/licenses/moonlight-web-stream` holds:

- `LICENSE`, the GPL;
- `SOURCE`: the commit, the source image's name and how to take the archive out;
- `third-party/`: the license files of every crate and package in that archive, of Rust's standard library and of musl, and an `INDEX` of their licenses.
  More than the binary links: sorting out what is linked could miss one.
  41 crates and 3 packages ship no license file; the index still names their license.

The archive is the source upstream's tag names.
The binary is upstream's build, and nothing here rebuilds it to compare.

    make bridge bridge-source
    podman create --name source ghcr.io/epheo/deskube-bridge-source:main none
    podman cp source:/ . && podman rm source      # the archive
    hack/bridge-e2e.sh                            # pair, stream, count frames
    RENDER=none hack/bridge-e2e.sh                # no GPU
    CUBE=1 SECS=60 CODEC=av1 hack/bridge-e2e.sh   # a moving picture
    KEEP=1 hack/bridge-e2e.sh                     # leaves the pod, prints its page's address

What it needs from a pod:

- Any UID in group 0, no capability, no privilege escalation. Its root can be read-only.
- A volume at `/moonlight-web/server`.
  `data.json` there holds its users, the Sunshine it paired with and the private key of that pairing.
  Without a volume a restart forgets the pairing; on a read-only root it only logs that it cannot write.
- One TCP port, 8080 unless `BIND_ADDRESS` names another, for the page, the API and the stream.
- `FORWARDED_HEADER`: the request header in which its reverse proxy names the signed in user.
  It believes that header from any caller.
  The proxy and the desktop beside it both reach the port: a pod's containers share one network, and no NetworkPolicy stands between them.
  So the proxy is the only gate for everyone else, and nothing else may lead to the port.
  The proxy must drop any such header a client sent, and set its own.
- `PATH_PREFIX` when the proxy serves it under a path, and `LOG_LEVEL`.

The image starts the bridge from `/moonlight-web/config.json`, outside the state volume, where the bridge cannot write.
The environment still wins over it for the four settings above. It changes two of upstream's defaults:

- No admin by first login. Upstream makes the first caller of `/api/login` the admin of a new bridge, header or not.
  With that off the bridge has no admin: nothing changes its roles through the API.
- No ICE server. Upstream's default hands the addresses of every WebRTC attempt to Google's STUN servers.

The stream rides the HTTP port as a WebSocket, or WebRTC on one UDP port per stream (`WEBRTC_PORT_RANGE`).
The page tries WebRTC first and falls back to the WebSocket after 15 s.
`dataTransport=websocket` in its address skips WebRTC:
`<prefix>/stream.html?hostId=<host>&appId=<app>&dataTransport=websocket`.

What a launcher calls, under `<prefix>/api`, with the header set:

    GET    /hosts                                              the hosts it knows, and whether each is paired
    POST   /host   {"address":"127.0.0.1","http_port":47989}   adds Sunshine, answers its host_id
    POST   /pair   {"host_id":N}                               a line {"Pin":"1234"}, then {"Paired":{...}} or "PairError"
    GET    /apps?host_id=N                                     an app_id per title
    POST   /host/cancel   {"host_id":N}                        closes the running app
    DELETE /host?host_id=N                                     forgets the host and its pairing

The PIN goes to Sunshine's `/api/pin`, as Moonlight's does.

Result 2026-11-28, Ryzen AI Max+ 395, Radeon 8060S, podman 6.2, the desktop image of fff8b21 with Sunshine 2026.1127.
Both containers ran as an arbitrary UID in group 0 with no capability, the bridge on a read-only root.
Frames counted on the WebSocket, 1920x1080 at 60 fps asked:

    GPU      H.264   60.0 fps over 60 s   a Vulkan cube turning
    GPU      HEVC    60.0 fps over 30 s   a Vulkan cube turning
    GPU      AV1     60.0 fps over 30 s   a Vulkan cube turning
    no GPU   H.264   60.0 fps over 30 s   a Vulkan cube turning
    no GPU   H.264   28.1 fps over 30 s   a still desktop

- The bridge took 1.7 % of one CPU with the GPU, 2.2 % without, and 18 MiB of resident memory at most.
- The pairing survived a restart of the bridge.
- `/api/login` without the header made no admin, asked from the host and from the desktop container. The image before the config answered 200.
- The bridge named no ICE server, in its config and to a browser. The image before the config named Google's two.
- A client that answered the bridge's pings 300 ms late got 7.9 fps and 7 key frames in 15 s: the test fails on more than 3.
- Headless Chromium 157 played the stream in the bridge's own page, over the WebSocket: its video element counted 1182 frames in 19.6 s.
  Keys typed in that page opened a terminal on the desktop and ran a command in it.
- Left to WebRTC first, with no UDP port published, the page showed its first picture 19 s later.

Not run: WebRTC, another browser, a cluster, a gamepad, the clipboard, sound heard by a person, a build from the source archive.

What bit:

- The archive's binary is not executable, and its files belong to the UID that built them.
- Closing the page leaves the app running, as closing Moonlight does. `POST /host/cancel` closes it.
- A bridge that kept its pairing beside a Sunshine that lost its own still lists the host as paired.
  `/apps` then answers 500 and `/pair` answers "PairError". Forget the host, add it and pair again.
- `POST /host` twice makes two hosts: list them first.
- Every answer says `Cache-Control: no-store`, the page's 6 MB of scripts included.
- Without a GPU a still desktop streams at about 28 fps, here and on GitHub's runner alike.
  Sunshine sets itself a minimum of half the asked rate and repeats a picture that does not change.
  That rate measures no encoder and no bridge, so CI streams a turning cube.
- moonlight-common-rust carries moonlight-common-c as a submodule. 3.0.2 does not link it: its `Cargo.lock` has no moonlight-common-sys, and the binary holds none of its symbols.
  The archive has it all the same.
- podman gives a read-only root a writable `/tmp` and `/run`. A cluster does not, so the test turns them off.

## Copy and paste

Moonlight's protocol carries no clipboard, so text goes beside the stream.
`deskube-clipboard`, in the base image, moves it between the session's Wayland clipboard and the door.
The buttons are on the door's page around the player.
The person moves text on purpose: nothing syncs by itself.

    POST /set   a text/plain; charset=utf-8 body goes on the clipboard
    POST /get   what the clipboard holds as text/plain

Nothing else is answered: another path is 404, another method 405.
Every answer says `Cache-Control: no-store` and `X-Content-Type-Options: nosniff`.

    /set  204  on the clipboard
          400  not valid UTF-8
          413  over 1 MiB
          415  a Content-Type other than text/plain, or a charset other than utf-8
    /get  200  text/plain; charset=utf-8, at most 1 MiB
          204  nothing copied, or empty text
          413  over 1 MiB
          415  no text/plain offered, an image for one; or text that is not valid UTF-8
    both  502  wl-copy or wl-paste failed
          503  another call held the clipboard for 5 s; for /set, /dev/shm is not memory
          504  no end in 5 s

How:

- It runs `wl-copy` and `wl-paste` of wl-clipboard with fixed arguments, the text on stdin and stdout. No shell.
- `/get` asks for `text/plain;charset=utf-8`, else `text/plain`.
  It passes on no type name it was offered: the program that owns the clipboard chose those.
- `/set` offers what wl-copy offers for text: `text/plain;charset=utf-8`, `text/plain`, `TEXT`, `STRING`, `UTF8_STRING`.
  The last three are the names some programs ask text by.
- 1 MiB and 5 s, both ways.
  The program that owns the clipboard writes what wl-paste reads, and may never stop or never close.
  A timeout kills wl-paste and the cat it copies through.
- One call at a time.
- wl-copy keeps the text in a file under `TMPDIR`, unlinked but on that file system, for as long as it owns the clipboard.
  `/tmp` would be the node's disk, so the agent gives it `/dev/shm`, the operator's memory emptyDir, and refuses `/set` when that is not tmpfs.
- It logs one line per call: path, status, sizes, time, the error.
  Never the text, nor a type name offered.

What it needs from a pod:

- Nothing the desktop does not have.
  desk-session starts it on the session's socket, as the desktop's UID with no capability, starts it again when it exits, and stops it with the session.
- Its port: 8091 on every IPv4 address, `DESKUBE_CLIPBOARD_PORT` for another.
  Plain HTTP, no login.
  Whoever reaches the port reads and writes the clipboard, so nothing but the door may: the operator's NetworkPolicy, as for the bridge.
  The desktop's own programs reach it too; they could read and write the clipboard already.
- `DESKUBE_CLIPBOARD=on` starts it; unset, off or any other value starts nothing, and nothing listens on 8091.
  The operator sets it both ways: on when `expose.clipboard` allows it, which is when its NetworkPolicy admits doors, off otherwise.
  A provider with data-loss rules turns it off per class.

The agent is Go, one static binary of the standard library alone, 5.9 MB.
It needs an HTTP server with limits on time and size, and processes it can kill as a group.
A shell script would put the text through the shell.
Python is not in the base image, and would add more than the binary.
With wl-clipboard, 0.15 MB, the base grows by 6.1 MB.

    make desktop
    hack/clipboard-e2e.sh              # the calls, the caps, a non-text clipboard, owners that never end, off
    KEEP=1 hack/clipboard-e2e.sh       # leaves the containers

Result 2026-11-30, podman 6.2, the desktop image of this change on Fedora 45, no GPU, UID 12345 in group 0, no capability.
The test builds a clipboard owner of its own, `hack/clipboard/owner.c`: wl-copy reads all of its input before it offers, so it cannot be one that never ends.

    set, read inside with wl-paste          a line of UTF-8 with shell syntax, run by nothing, 1 ms
    copied inside with wl-copy, get         a line of UTF-8, 1 ms
    1 MiB, both ways                        204 and 200, 2 ms each
    1 MiB and a byte, both ways             413; the clipboard kept what it had
    an image on the clipboard               415
    an owner that streams without end       413 in 8 ms
    an owner that never closes              504 after 5.0 s, no wl-paste or cat left, the next calls work
    DESKUBE_CLIPBOARD unset                 no agent, nothing on 8091

- The agent listened on 0.0.0.0:8091 and ran as UID 12345 with no capability.
- wl-copy's buffer was an unlinked file in `/dev/shm`.
- The text was in no file of `/tmp`, the home or `/dev/shm`, and not in the log.
- The agent killed was started again.
- The session stopped with it at once, exit 0.

Not run: a cluster, the door, a browser, a program of the desktop such as Chromium as the owner.

## Games

`steam/` sits on base, so there is no desktop behind the game: the app
list holds one entry, and the base's sway config leaves the keyboard
nothing to reach. The compositor stays sway because it is 4 MiB of the
image and the proven path for gamescope, Sunshine's capture and the
input shim. cage, the wlroots kiosk, would give the same by construction (it has screencopy, virtual input and
output management) at the price of a second session path. gamescope
alone as the compositor is out: Sunshine cannot capture it.

## Pinball

`vpx/` is the desktop with Visual Pinball X 10.9.0 beta, VPX's own Linux build, under `/opt/vpinball`.
Not Wine: VPX runs on Wayland itself, through SDL3.
A beta: VPX's newest stable Linux build is 10.8.0, from January 2025.

- Apps and the desktop's right click hold Visual Pinball X: it opens VPX's table wheel, fullscreen.
- The image holds no table but VPX's example.
  Tables, and the ROMs PinMAME plays them with, belong to their authors and makers: each person brings their own.
- The first start in a home that never ran VPX writes its settings, `~/.local/share/VPinballX/10.9/VPinballX.ini`, and VPX keeps them after.
  The wheel lists every table under `~/Tables` and `~/Downloads`.
- The first start in a home with no `~/Tables` puts VPX's example in `~/Tables/Example Table`.
- A person downloads a table with Chromium.
  A `.vpx` or `.vpz` shows on the wheel as it lands in `~/Downloads`.
  An archive opens in the terminal, into a folder of its own:

      mkdir -p ~/Tables/"Table Name" && bsdtar -xf ~/Downloads/table.zip -C ~/Tables/"Table Name"

- A table's ROM, a zip left whole, goes in its folder's `pinmame/roms/`, as VPX's `docs/FileLayout.md` lays out.
- VPX is fullscreen over the panel: its keys are the way out.
  - F12 opens VPX's menu, on the wheel and in a table.
  - Esc in a table goes back to the wheel.
  - Esc on the wheel quits VPX.

Licenses, in `/usr/share/licenses/vpinball`:

- `license.txt`: VPX is GPLv3+ in most of its files.
  The rest keeps its older license, which says redistributions may not be sold, nor used in a commercial product or activity.
- PinMAME, which plays the ROM tables, says selling it is not allowed, and its source may not be used in a commercial product without its authors' written authorization.
- The FFmpeg VPX bundles is built under the GPL.
- `SOURCE` names the source image, `ghcr.io/epheo/deskube-vpx-source`, under the same tag, and how to take its archive out.
  It holds VPX at its tag's commit, every archive the scripts of VPX's Linux build download, and the repositories they clone by branch, with each commit.
  CI pushes it before the image.
- `third-party/` holds those archives' license files, and `SOURCES` lists them.

Without a GPU, Mesa draws on the CPU.
`vpx/check.sh` runs it with no GPU, as an arbitrary UID in group 0:

- no file capability in the image;
- the panel and menus load, and labwc's menu starts VPX;
- the wheel lists the example table;
- the example table plays 40 s, no crash, drawn through Vulkan or OpenGL, not bgfx's no-op renderer.

It does not measure the frame rate.

Not run: a person playing it through the stream, a GPU, a VM, a table with a ROM.

## Open

- A real game from a Steam library, keyboard and mouse.
- Gamepads between tenants, set aside on 2026-10-05: a node agent that
  creates the devices and shows each desktop only its own, instead of
  the real uinput inside.
- A full desktop (Plasma with KWin capture) instead of labwc. The shim
  speaks the wlroots protocols, KWin needs its own injection path.

## License

Apache 2.0, see LICENSE.
The bridge image holds moonlight-web-stream, which is GPL-3.0-or-later; see its section.
The base image holds Sunshine, which is GPL-3.0-only; see its section.
