# Task entry points: Workbench's fourteen shared targets plus WindowHop's `strings` pair.
# `make validate` runs on every change in CI; `make check CONFIGURATION=release` is the
# path-filtered build job. No target publishes anything: only the tag workflow does.

.DEFAULT_GOAL := help

# Optional and never committed: LOCAL_SIGNING_IDENTITY for local builds (.env.example). A worktree
# without a .env reads the main checkout's, so its builds keep the same identity (#161).
-include .env
ifeq ($(LOCAL_SIGNING_IDENTITY)$(DEVELOPER_ID_IDENTITY),)
-include $(shell git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)/../.env
endif
export LOCAL_SIGNING_IDENTITY

.PHONY: help build test test-kit test-mac lint format validate strings strings-check \
	check check-portable check-mac \
	app dmg icon screenshots keys appcast clean

# Any compiler warning fails `build` and `test`, locally and in CI. Package.swift turns
# warnings into errors (`.treatAllWarnings(as: .error)`), but some Swift 6 diagnostics stay
# warnings anyway, so scripts/fail-on-warnings.sh also fails on any `warning:` line for a
# file of this repository outside .build*. Plain `swift build` does not run that second check.
CONFIGURATION ?= debug

# Build output goes to a folder Spotlight does not index (workbench#1517). Every script that
# calls SwiftPM or looks for its products reads the same variable.
SWIFT_SCRATCH ?= .build.noindex
export SWIFT_SCRATCH
SCRATCH := --scratch-path "$(SWIFT_SCRATCH)"
SWIFT_SOURCES ?= Sources Tests

# The test targets that build and run on Linux too. `~/Library/Preferences` exists on macOS only.
KIT_TESTS := ^WindowHopKitTests\.
LEAK_CHECK := $(if $(filter Darwin,$(shell uname -s)),scripts/check-test-defaults-leak.sh)

# FORCE=1 lets `app` and `dmg` replace an existing bundle, archive or disk image.
FORCE ?=
FORCE_FLAG := $(if $(filter 1,$(FORCE)),--force,)

# `appcast` inputs, for a rehearsal or a recovery; the release workflow calls the script itself.
VERSION ?=
BUILD_NUMBER ?=
ARCHIVE ?=
SIGNATURE ?=
SITE_HOST = $(strip $(shell cat site/CNAME))

help: ## List the targets
	@awk 'BEGIN {FS = ":.*## "} /^[a-z-]+:.*## / {printf "  make %-14s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

build: ## Build (CONFIGURATION=debug|release); fails on any warning
	scripts/fail-on-warnings.sh -- swift build $(SCRATCH) -c $(CONFIGURATION)

test: test-kit test-mac ## Every test; fails on any warning or a leaked test defaults suite

test-kit: ## The tests that need no Mac, on macOS or Linux (#191)
	$(LEAK_CHECK) scripts/fail-on-warnings.sh -- swift test $(SCRATCH) --filter '$(KIT_TESTS)'

# One at a time: AppKit state is process-wide, and Xcode 26's SwiftPM runs every target in one process.
test-mac: ## The tests that need a Mac
	$(LEAK_CHECK) scripts/fail-on-warnings.sh -- swift test $(SCRATCH) --no-parallel --skip '$(KIT_TESTS)'

# Both tools read the repository-root .swiftlint.yml and .swift-format, which are unchanged
# copies of the shared Workbench files; --strict turns every warning into a failure.
lint: ## SwiftLint, then swift-format lint; read-only, fails on any finding
	swiftlint lint --strict --quiet
	swift format lint --strict --recursive $(SWIFT_SOURCES)

format: ## Rewrite the sources with swift-format (the only target that edits sources)
	swift format format --in-place --recursive $(SWIFT_SOURCES)

validate: ## Repository invariants, the static site and the release-script fixtures
	scripts/validate.sh
	python3 scripts/swift_layers.py
	python3 scripts/text_check.py .
	python3 scripts/issue_links.py . --repo martonpaulo/windowhop
	python3 scripts/dry_check.py
	python3 scripts/sleep_guard.py .

strings: ## Regenerate Support/Localizable.xcstrings from the sources
	scripts/strings.sh

strings-check: ## Fail when the String Catalog is out of date with the sources
	scripts/strings.sh --check

# CI runs the two halves on two systems, so no test runs twice: `check-portable` on Linux and
# `check-mac` on macOS (.github/workflows/validate.yml). `check` is both, on a Mac.
check: build lint test validate strings-check ## Everything a commit needs, stopping at the first failure

check-portable: lint test-kit validate ## The half that needs no Mac

check-mac: build test-mac strings-check ## The half that needs a Mac
	scripts/tests/verify-minimum-macos-tests.sh

app: ## build/WindowHop.app and its update zip (signed with LOCAL_SIGNING_IDENTITY, else DEVELOPER_ID_IDENTITY, else ad-hoc; FORCE=1 replaces)
	scripts/package-app.sh $(FORCE_FLAG)

dmg: app ## The branded DMG from build/WindowHop.app, with the committed art (FORCE=1 replaces)
	scripts/make-dmg.sh $(FORCE_FLAG)

ICTOOL ?= $(shell xcode-select -p)/../Applications/Icon Composer.app/Contents/Executables/ictool
ICON_EXPORT = "$(ICTOOL)" "$(CURDIR)/Support/AppIcon.icon" --export-image --platform macOS --scale 1

# Support/AppIcon.icon is the icon's one source; package-app.sh compiles it with actool. The other art
# is committed too: regenerate it only after changing the icon or a generator. artifacts/ keeps the
# four appearances to look at.
icon: ## Regenerate the favicons, page icons, installer icon and DMG background from AppIcon.icon
	mkdir -p artifacts/icon
	for r in Default Dark ClearLight; do \
		$(ICON_EXPORT) --output-file "$(CURDIR)/artifacts/icon/$$r.png" --rendition $$r --width 824 --height 824 >/dev/null || exit 1; done
	$(ICON_EXPORT) --output-file "$(CURDIR)/artifacts/icon/TintedDark.png" --rendition TintedDark \
		--tint-color 0.25 --tint-strength 0.75 --width 824 --height 824 >/dev/null
	scripts/make-icon.swift --page-icon artifacts/icon/Default.png artifacts/icon/AppIcon-1024.png
	scripts/make-icon.swift --favicon site artifacts/icon/AppIcon-1024.png
	scripts/render-installer-icon.swift
	scripts/render-dmg-background.swift
	tiffutil -cathidpicheck artifacts/dmg-bg.png artifacts/dmg-bg@2x.png \
		-out Support/WindowHopInstallerBackground.tiff

# capture-screenshots.sh drives the debug binary, so it builds that first.
screenshots: ## Capture site/screenshots/ at 2x (Screen Recording permission; a 1x Mac gets a temporary 2x display)
	$(MAKE) build CONFIGURATION=debug
	scripts/capture-screenshots.sh

keys: ## Once per machine: the Sparkle key in the login Keychain matches SUPublicEDKey
	scripts/make-keys.sh

appcast: ## Add one appcast.xml entry: VERSION, BUILD_NUMBER, ARCHIVE and SIGNATURE are required
	scripts/make-appcast.sh --version "$(VERSION)" --build-number "$(BUILD_NUMBER)" \
		--archive "$(ARCHIVE)" --signature '$(SIGNATURE)' \
		--release-notes-url "https://$(SITE_HOST)/release-notes/{version}/update/" \
		--full-release-notes-url "https://$(SITE_HOST)/release-notes/"

clean: ## Remove the SwiftPM build, build/ and artifacts/
	rm -rf .build .build.noindex build artifacts
