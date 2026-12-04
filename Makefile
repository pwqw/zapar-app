SHELL := /bin/bash
.DEFAULT_GOAL := help

IMAGE_NAME ?= koel-dev
FLUTTER_VERSION ?= 3.41.6
CONTAINER_NAME ?= koel-dev

PROJECT_DIR := $(abspath $(dir $(lastword $(MAKEFILE_LIST))))
PROJECT_HASH := $(shell printf '%s' '$(PROJECT_DIR)' | sha256sum | cut -c1-12)

IMAGE_TAG := $(IMAGE_NAME):$(FLUTTER_VERSION)
PUB_CACHE_VOLUME := $(IMAGE_NAME)-pub-cache-$(FLUTTER_VERSION)
DART_TOOL_VOLUME := $(IMAGE_NAME)-dart-tool-$(FLUTTER_VERSION)-$(PROJECT_HASH)
BUILD_VOLUME := $(IMAGE_NAME)-build-$(FLUTTER_VERSION)-$(PROJECT_HASH)

DOCKER_RUN := docker run --rm \
	-v "$(PROJECT_DIR)":/app \
	-v "$(PUB_CACHE_VOLUME)":/var/pub-cache \
	-v "$(DART_TOOL_VOLUME)":/app/.dart_tool \
	-v "$(BUILD_VOLUME)":/app/build \
	-w /app \
	$(IMAGE_TAG)

# Formatting writes into the bind mount, so run it as the caller and keep HOME writable.
DOCKER_RUN_USER := docker run --rm \
	--user "$$(id -u):$$(id -g)" \
	-e HOME=/tmp \
	-v "$(PROJECT_DIR)":/app \
	-w /app \
	$(IMAGE_TAG)

.PHONY: help build dev shell analyze format test mocks guards clean doctor stop logs

help: ## List available targets
	@awk 'BEGIN {FS = ":.*?## "} /^[a-zA-Z_-]+:.*?## / {printf "  \033[36m%-10s\033[0m %s\n", $$1, $$2}' $(MAKEFILE_LIST)

build: ## Build the Flutter 3.41.6 web development image
	docker build \
		--build-arg FLUTTER_VERSION=$(FLUTTER_VERSION) \
		-t $(IMAGE_TAG) \
		-t $(IMAGE_NAME):latest \
		.

dev: ## Run the web app on http://localhost:8080
	docker run --rm -it \
		--name $(CONTAINER_NAME) \
		-p 8080:8080 \
		-v "$(PROJECT_DIR)":/app \
		-v "$(PUB_CACHE_VOLUME)":/var/pub-cache \
		-v "$(DART_TOOL_VOLUME)":/app/.dart_tool \
		-v "$(BUILD_VOLUME)":/app/build \
		-w /app \
		$(IMAGE_TAG) \
		flutter run -d web-server --web-hostname 0.0.0.0 --web-port 8080 \
		--dart-define=KOEL_HOST=$${KOEL_HOST:-https://zap.ar}

shell: ## Open an interactive shell in the development image
	docker run --rm -it \
		-v "$(PROJECT_DIR)":/app \
		-v "$(PUB_CACHE_VOLUME)":/var/pub-cache \
		-v "$(DART_TOOL_VOLUME)":/app/.dart_tool \
		-v "$(BUILD_VOLUME)":/app/build \
		-w /app \
		$(IMAGE_TAG) \
		bash

analyze: ## Run flutter analyze in Docker
	$(DOCKER_RUN) flutter analyze --no-fatal-infos

format: ## Format Dart sources in Docker
	$(DOCKER_RUN_USER) dart format .

test: ## Run build_runner and the test suite in Docker
	$(DOCKER_RUN) bash -c 'dart run build_runner build --delete-conflicting-outputs && flutter test'

mocks: ## Regenerate mocks with build_runner in Docker
	$(DOCKER_RUN) dart run build_runner build --delete-conflicting-outputs

# Guards need Node, which the host does not have, so the image installs the distro nodejs.
guards: ## Run repository guards with Node in Docker
	$(DOCKER_RUN) bash -c 'node --test scripts/guards/*.test.mjs \
		&& node scripts/guards/agentic-docs-guard.mjs \
		&& node scripts/guards/package-identity-guard.mjs \
		&& node scripts/guards/release-version-guard.mjs \
		&& node scripts/guards/android-network-guard.mjs'

clean: ## Remove build output and per-project container caches
	$(DOCKER_RUN) flutter clean
	docker volume rm -f $(DART_TOOL_VOLUME) $(BUILD_VOLUME)

doctor: ## Show flutter doctor output from the image
	$(DOCKER_RUN) flutter doctor -v

stop: ## Stop the running development container
	-docker stop $(CONTAINER_NAME)

logs: ## Follow the development container logs
	docker logs -f $(CONTAINER_NAME)
