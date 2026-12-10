# Container images for DeskuBe desktops. The operator,
# github.com/epheo/deskube, only knows these images by name.
CONTAINER_TOOL ?= podman
REGISTRY ?= ghcr.io/epheo
# A tag of your own keeps parallel builds from replacing each other's images.
TAG ?= main
BASE_IMG ?= $(REGISTRY)/deskube-base:$(TAG)
DESKTOP_IMG ?= $(REGISTRY)/deskube-desktop:$(TAG)
AGENT_WORKER_IMG ?= $(REGISTRY)/deskube-agent-worker:$(TAG)
VPX_IMG ?= $(REGISTRY)/deskube-vpx:$(TAG)
# VPX is GPL: whoever gets its image must be able to get this one.
VPX_SOURCE_IMG ?= $(REGISTRY)/deskube-vpx-source:$(TAG)
STEAM_IMG ?= $(REGISTRY)/deskube-steam:$(TAG)
BRIDGE_IMG ?= $(REGISTRY)/deskube-bridge:$(TAG)
# The bridge is GPL: whoever gets its image must be able to get this one.
BRIDGE_SOURCE_IMG ?= $(REGISTRY)/deskube-bridge-source:$(TAG)
MOONLIGHT_CLI_IMG ?= moonlight-cli
# One app alone on the output. Each directory builds deskube-<directory>.
APPS = brave alacritty evolution bench blender
# CI adds labels here, such as the source repository ghcr links a package to.
BUILD_FLAGS ?=
# Sunshine's RPMs and their source, about 400 MB. Each release builds in an image of 3 GB.
SUNSHINE_OUT ?= sunshine/out
# The releases base/pins covers.
SUNSHINE_FEDORA ?= 45 46
SHELLCHECK_IMG ?= docker.io/koalaman/shellcheck:v0.11.0
HADOLINT_IMG ?= docker.io/hadolint/hadolint:v2.15.1
ACTIONLINT_IMG ?= docker.io/rhysd/actionlint:1.7.12
# Found by shebang: most scripts have no extension.
SCRIPTS = $(shell git ls-files | xargs awk 'FNR == 1 && /^#!.*[\/ ](ba)?sh$$/ { print FILENAME }')
LINT = $(CONTAINER_TOOL) run --rm --security-opt label=disable -v $(CURDIR):/src:ro -w /src

.PHONY: help
help: ## Show this help.
	@awk 'BEGIN {FS = ":.*##"} /^[a-zA-Z_-]+:.*?##/ { printf "  %-16s %s\n", $$1, $$2 }' $(MAKEFILE_LIST)

.PHONY: base
base: ## Build the base image: compositor, Sunshine, the shim, nothing to reach.
	$(CONTAINER_TOOL) build $(BUILD_FLAGS) -t $(BASE_IMG) base

.PHONY: desktop
desktop: base ## Build the desktop image: labwc, a panel, a terminal, Chromium, LibreOffice, Evolution.
	$(CONTAINER_TOOL) build $(BUILD_FLAGS) -t $(DESKTOP_IMG) --build-arg BASE=$(BASE_IMG) desktop

.PHONY: agent-worker
agent-worker: desktop ## Build the desktop coding agents work in: toolchains, VSCodium, the agents.
	$(CONTAINER_TOOL) build $(BUILD_FLAGS) -t $(AGENT_WORKER_IMG) --build-arg BASE=$(DESKTOP_IMG) agent-worker

.PHONY: vpx
vpx: desktop ## Build the desktop with Visual Pinball X, and no table but its example.
	$(CONTAINER_TOOL) build $(BUILD_FLAGS) -t $(VPX_IMG) --build-arg BASE=$(DESKTOP_IMG) --build-arg SOURCE_IMG=$(VPX_SOURCE_IMG) vpx

.PHONY: vpx-source
vpx-source: ## Build the image that holds Visual Pinball X's source in one archive.
	$(CONTAINER_TOOL) build $(BUILD_FLAGS) -t $(VPX_SOURCE_IMG) --target vpx-source vpx

.PHONY: steam
steam: base ## Build the Steam image on the base image.
	$(CONTAINER_TOOL) build $(BUILD_FLAGS) -t $(STEAM_IMG) --build-arg BASE=$(BASE_IMG) steam

.PHONY: apps $(APPS)
apps: $(APPS) ## Build the single app images on the base image.
$(APPS): base
	$(CONTAINER_TOOL) build $(BUILD_FLAGS) -t $(REGISTRY)/deskube-$@:$(TAG) --build-arg BASE=$(BASE_IMG) $@

.PHONY: bridge
bridge: ## Build the web bridge that streams a desktop to a browser.
	$(CONTAINER_TOOL) build $(BUILD_FLAGS) -t $(BRIDGE_IMG) --build-arg SOURCE_IMG=$(BRIDGE_SOURCE_IMG) bridge

.PHONY: bridge-source
bridge-source: ## Build the image that holds the bridge's source in one archive.
	$(CONTAINER_TOOL) build $(BUILD_FLAGS) -t $(BRIDGE_SOURCE_IMG) --target bridge-source bridge

.PHONY: moonlight-cli
moonlight-cli: ## Build the headless Moonlight client hack/e2e.sh streams with.
	$(CONTAINER_TOOL) build $(BUILD_FLAGS) -t $(MOONLIGHT_CLI_IMG) moonlight-cli

.PHONY: sunshine
sunshine: ## Build Sunshine with no CUDA, its RPMs and their source, into SUNSHINE_OUT.
	CONTAINER_TOOL="$(CONTAINER_TOOL)" sunshine/build.sh source $(SUNSHINE_OUT)
	CONTAINER_TOOL="$(CONTAINER_TOOL)" sunshine/build.sh rpm $(SUNSHINE_OUT) $(SUNSHINE_FEDORA)

.PHONY: lint
lint: ## Lint the shell scripts, the Containerfiles and the CI workflow.
	$(LINT) $(SHELLCHECK_IMG) $(SCRIPTS)
	$(LINT) $(HADOLINT_IMG) /bin/hadolint */Containerfile
	$(LINT) $(ACTIONLINT_IMG)

.PHONY: push
push: ## Push the base, desktop, agent desktop, pinball and its source, Steam, single app, bridge and bridge source images.
	$(CONTAINER_TOOL) push $(BASE_IMG)
	$(CONTAINER_TOOL) push $(DESKTOP_IMG)
	$(CONTAINER_TOOL) push $(AGENT_WORKER_IMG)
	# VPX is GPL: its source is out before it, never after.
	$(CONTAINER_TOOL) push $(VPX_SOURCE_IMG)
	$(CONTAINER_TOOL) push $(VPX_IMG)
	$(CONTAINER_TOOL) push $(STEAM_IMG)
	# The bridge is GPL: its source is out before it, never after.
	$(CONTAINER_TOOL) push $(BRIDGE_SOURCE_IMG)
	$(CONTAINER_TOOL) push $(BRIDGE_IMG)
	for a in $(APPS); do $(CONTAINER_TOOL) push $(REGISTRY)/deskube-$$a:$(TAG) || exit 1; done
