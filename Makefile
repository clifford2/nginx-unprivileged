# SPDX-FileCopyrightText: © 2026 Clifford Weinmann <https://www.cliffordweinmann.com/>
# SPDX-License-Identifier: MIT-0

### Config ###
# Set REGISTRY value to login during "make push-release"
# REGISTRY := registry.example.com
# Set REPOBASE value to image base name (excluding "/$(IMGBASENAME):tag" suffix) for "make push-release"
# REPOBASE := $(REGISTRY)/mynamespace
# Public image (REPOBASE := ghcr.io/clifford2) is built by GitHub Action
REPOBASE := ghcr.io/clifford2
IMGBASENAME := nginx-unprivileged
DEVPORT := 8080

# Get info used in image labels
BUILD_TIME := $(shell TZ=UTC date '+%Y-%m-%dT%H:%M:%SZ')
GIT_REVISION := $(shell git rev-parse @)

# Construct image names & tags
NGINX_VERSION := "1.31.9"
BUILD_DATE := $(shell TZ=UTC date '+%Y%m%d')
IMG_BUILD := "1"
APP_VERSION := "$(NGINX_VERSION)-$(BUILD_DATE).$(IMG_BUILD)"
IMGDEVTAG:= localhost/$(IMGBASENAME):dev
IMGRELNAME := $(REPOBASE)/$(IMGBASENAME)
IMGRELTAG := $(IMGRELNAME):$(APP_VERSION)

# Use podman or docker?
ifeq ($(shell command -v podman 2> /dev/null),)
	CONTAINER_ENGINE := docker
else
	CONTAINER_ENGINE := podman
endif

BUILD_ARGS := --build-arg APP_VERSION="$(APP_VERSION)" --build-arg NGINX_VERSION="$(NGINX_VERSION)" --build-arg BUILD_DATE="$(BUILD_DATE)" --build-arg=BUILD_TIME="$(BUILD_TIME)" --build-arg=GIT_REVISION="$(GIT_REVISION)"
ifeq ($(CONTAINER_ENGINE),podman)
	BUILDARCH := $(shell podman version --format '{{.Client.OsArch}}' | cut -d/ -f2)
	BUILD_NOLOAD := podman build $(BUILD_ARGS)
	BUILD_CMD := $(BUILD_NOLOAD)
	DIGEST_CMD := podman inspect --format "{{.Digest}}"
	RUN_CMD := podman run --replace
else
	BUILDARCH := $(shell docker version --format '{{.Client.Arch}}')
	BUILD_NOLOAD := docker buildx build -f Containerfile $(BUILD_ARGS)
	BUILD_CMD := $(BUILD_NOLOAD) --load --read-only
	DIGEST_CMD := docker inspect --format "{{.Id}}"
	RUN_CMD := docker run --read-only
endif

# Default target: show typical targets
.PHONY: help
help:
	@echo "No default target configured - please specify the desired target:"
	@echo ""
	@echo "Development targets:"
	@echo ""
	@echo "normal cycle:"
	@echo "  check-depends:      Verify that all external dependencies are available"
	@echo "  build-dev:          Build development image"
	@echo "  test-dev:           Test the development image (Trivy, curl)"
	@echo "  open-dev:           Run development container & open in browser"
	@echo "  stop-dev:           Stop development container"
	@echo "additional testing:"
	@echo "  run-dev:            Run development container on port $(DEVPORT)"
	@echo ""
	@echo "Release steps:"
	@echo ""
	@echo "  reuse lint:         Check license compliance"
	@echo "  # Increment container image version"
	@echo "  # Commit before build to get correct GIT commit tag into image"
	@echo "  git add . && git commit: Commit changes to version control (need tag for build)"
	@echo "  make build-release: Build release images"
	@echo "  make test-release:  Test the release image (Trivy, curl)"
	@echo "  make sbom-release:  Generate Trivy SBOM & commit to source"
	@echo "  make git-tag-push:  Tag git repo with current version & push"
	@echo "  $(CONTAINER_ENGINE) login ghcr.io"
	@echo "  make push-release:  Push release image"
	@echo ""
	@echo "Optional release targets:"
	@echo ""
	@echo "  run-release-v[123]: Run DEFAULT release container on port $(DEVPORT)"
	@echo "  stop-release:       Stop release container"
	@echo ""
	@echo "We're using $(CONTAINER_ENGINE) on $(BUILDARCH)"
	@echo "Would build version $(APP_VERSION)"
	@echo "DEV image: $(IMGDEVTAG)"
	@echo "RELEASE images: $(IMGRELNAME):$(shell ./build/getver patch '<majorversion>')"

# Get sha256 digest for latest DEV image
.PHONY: get-dev-image-digests
get-dev-image-digests:
	echo "Image $${IMGDEVTAG} digest:"
	$(DIGEST_CMD) $${IMGDEVTAG}

# Get sha256 digest for latest RELEASE image
.PHONY: get-release-image-digests
get-release-image-digests:
	echo "Image $(IMGRELTAG) digest:"
	$(DIGEST_CMD) $(IMGRELTAG)

# Build DEV image
.PHONY: build-dev
build-dev:
	$(BUILD_CMD) -t $(IMGDEVTAG) .

# Run DEV instance with default colour
.PHONY: run-dev
run-dev:
	$(RUN_CMD) --rm -d -p 127.0.0.1:$(DEVPORT):8080 --name $(IMGBASENAME) --memory-reservation 16m --memory-reservation 32m $(IMGDEVTAG)
	@echo "The container should be accessible at http://0.0.0.0:$(DEVPORT)/"

# Stop DEV container
.PHONY: stop-dev
stop-dev:
	$(CONTAINER_ENGINE) stop $(IMGBASENAME)

# Run tests against DEV image
.PHONY: test-dev
test-dev: .check-test-deps
	@make --quiet run-dev
	@bash ./build/wait.sh
	@make --quiet stop-dev
	@test "$(CONTAINER_ENGINE)" = "podman" && systemctl --user start podman.socket
	CONTAINER_ENGINE=${CONTAINER_ENGINE} bash ./build/trivy.sh image $(IMGDEVTAG) --exit-code 1 --no-progress

# Start DEV instance & show results
.PHONY: open-dev
open-dev:
	@make --quiet run-dev
	@bash ./build/wait.sh
	@command -v xdg-open > /dev/null && (xdg-open http://0.0.0.0:$(DEVPORT)/index.html 2>/dev/null) || echo "Please open http://0.0.0.0:$(DEVPORT)/index.html manually in your browser"

# Build RELEASE images for all major versions
.PHONY: build-release
build-release:
	$(BUILD_CMD) -t $(IMGRELTAG) .

# Pull RELEASE images from GHCR
.PHONY: pull-release
pull-release:
	$(CONTAINER_ENGINE) pull $(IMGRELTAG)

# Start RELEASE container
.PHONY: run-release
run-release:
	$(RUN_CMD) --rm -d -p 127.0.0.1:$(DEVPORT):8080 --name $(IMGBASENAME) --memory-reservation 16m --memory-reservation 32m -e MESSAGE="Release" $(IMGRELTAG)
	@echo "The container should be accessible at http://0.0.0.0:$(DEVPORT)/"

# Stop RELEASE container
.PHONY: stop-release
stop-release:
	$(CONTAINER_ENGINE) stop $(IMGBASENAME)

# Run tests against RELEASE image
.PHONY: test-release
test-release: .check-test-deps
	@make --quiet run-release
	$(CONTAINER_ENGINE) ps -a
	bash ./build/wait.sh
	make --quiet stop-release
	test "$(CONTAINER_ENGINE)" = "podman" && systemctl --user start podman.socket || echo "No need to start podman socket"
	CONTAINER_ENGINE=${CONTAINER_ENGINE} bash ./build/trivy.sh image $(IMGRELTAG) --exit-code 1 --no-progress

# Create SPDX SBOM for release images for all major versions
.PHONY: sbom-release
sbom-release:
	@test -d sbom || mkdir sbom
	CONTAINER_ENGINE=${CONTAINER_ENGINE} bash ./build/trivy.sh image $(IMGRELTAG) --no-progress
	CONTAINER_ENGINE=${CONTAINER_ENGINE} bash ./build/trivy.sh image --scanners vuln --format spdx-json --output /sbom/sbom-v$(APP_VERSION).json $(IMGRELTAG)
	git add sbom/sbom-v$(APP_VERSION).json
	git commit -m "Added SBOM for $$(bash ./build/getver patches)"

# Push RELEASE images for all major versions
.PHONY: push-release
push-release:
	test ! -z "$(REGISTRY)" && $(CONTAINER_ENGINE) login $(REGISTRY) || echo 'Not logging into registry'
	$(CONTAINER_ENGINE) push $(IMGRELTAG)
	$(CONTAINER_ENGINE) tag $(IMGRELTAG) $(IMGRELNAME):latest
	$(CONTAINER_ENGINE) push $(IMGRELNAME):latest

# git tag with current APP_VERSION
.PHONY: .git-tag
.git-tag: .check-git-deps
	@git tag -m "Version $(APP_VERSION)" $(APP_VERSION)

# git push
.PHONY: .git-push
.git-push: .check-git-deps
	@git push --follow-tags

# git tag & push
.PHONY: git-tag-push
git-tag-push: .git-tag .git-push

# Verify that we have git installed
.PHONY: .check-git-deps
.check-git-deps:
	command -v git

# Install trivy scanner locally if not present
# Deprecated - we now run it in a container instead
.PHONY: .install-trivy
.install-trivy:
	@test -d ~/bin || mkdir ~/bin
	command -v trivy || (cd ~/bin && TRIVY_VERSION=`curl --location --silent https://api.github.com/repos/aquasecurity/trivy/releases/latest | jq '.name[1:]' -r` && echo "Version [$${TRIVY_VERSION}]" && curl --location --output trivy_Linux-64bit.tar.gz https://github.com/aquasecurity/trivy/releases/download/v$${TRIVY_VERSION}/trivy_$${TRIVY_VERSION}_Linux-64bit.tar.gz && tar -xzvf trivy_Linux-64bit.tar.gz trivy && rm trivy_Linux-64bit.tar.gz)
	export PATH=~/bin:$$PATH; trivy --version

# Verify that we have dependencies for testing targets installed
.PHONY: .check-test-deps
.check-test-deps:
	command -v awk
	command -v curl
	command -v jq

# Verify that we have all required dependencies installed
.PHONY: check-depends
check-depends: .check-git-deps .check-test-deps
	command -v podman || command -v docker
	command -v git
