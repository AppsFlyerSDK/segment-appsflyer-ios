SHELL := /usr/bin/env bash
.SHELLFLAGS := -euo pipefail -c
.DEFAULT_GOAL := help

SCHEME ?= segment-appsflyer-ios
SIMULATOR ?= iPhone 16 Pro
DESTINATION ?= platform=iOS Simulator,name=$(SIMULATOR)
SAMPLE_DIR := examples/SwiftSample
SAMPLE_APP := $(SAMPLE_DIR)/build/Build/Products/Debug-iphonesimulator/SwiftSample.app
SAMPLE_BUNDLE_ID := com.appsflyer.segment.SwiftSample

.PHONY: help deps test build-ios build-tvos sample sample-run e2e check clean

help: ## Show this help menu
	@grep -E '^[a-zA-Z0-9_-]+:.*?## .*$$' $(MAKEFILE_LIST) | sort | awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-12s\033[0m %s\n", $$1, $$2}'

deps: ## Resolve Swift package dependencies
	xcodebuild -resolvePackageDependencies -scheme $(SCHEME)

test: ## Run unit tests on an iOS simulator (override DESTINATION to pick one)
	xcodebuild test -scheme $(SCHEME) -destination '$(DESTINATION)'

build-ios: ## Build the package for the iOS simulator
	xcodebuild build -scheme $(SCHEME) -destination 'generic/platform=iOS Simulator'

build-tvos: ## Build the package for the tvOS simulator
	xcodebuild build -scheme $(SCHEME) -destination 'generic/platform=tvOS Simulator'

sample: ## Regenerate and build the SwiftSample app
	cd $(SAMPLE_DIR) && xcodegen generate
	xcodebuild build -project $(SAMPLE_DIR)/SwiftSample.xcodeproj -scheme SwiftSample \
		-destination 'generic/platform=iOS Simulator' -derivedDataPath $(SAMPLE_DIR)/build CODE_SIGNING_ALLOWED=NO

sample-run: sample ## Build via sample, then run on SIMULATOR and stream console
	xcrun simctl boot '$(SIMULATOR)' 2>/dev/null || true
	open -a Simulator
	xcrun simctl install '$(SIMULATOR)' $(SAMPLE_APP)
	xcrun simctl launch --console-pty --terminate-running-process '$(SIMULATOR)' $(SAMPLE_BUNDLE_ID)

e2e: ## Build SwiftSample and run local iOS E2E (.af-e2e/test-plan.json). Needs a booted simulator + jq.
	@command -v jq >/dev/null || { echo "jq is required (brew install jq)"; exit 1; }
	@INFO=$$(xcrun simctl list devices available -j | jq -r --arg sim '$(SIMULATOR)' \
		'[.devices[][] | select(.udid == $$sim or .name == $$sim)] | sort_by(.state != "Booted") | first | "\(.udid // "") \(.state // "")"'); \
	read -r UDID STATE <<< "$$INFO"; \
	if [ -z "$$UDID" ]; then echo "No available simulator matches '$(SIMULATOR)'"; exit 1; fi; \
	if [ "$$STATE" != "Booted" ]; then xcrun simctl boot "$$UDID"; fi; \
	if [ -z "$${CI:-}" ]; then open -a Simulator; fi; \
	IOS_UDID="$$UDID" ./scripts/af-scenario-runner.sh --platform ios --plan .af-e2e/test-plan.json --build

check: test build-tvos sample ## Run tests, the tvOS build, and the sample build

clean: ## Remove local build artifacts
	rm -rf .build $(SAMPLE_DIR)/build .af-e2e/reports/*
