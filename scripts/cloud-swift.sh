#!/usr/bin/env bash
# Installs the Swift release of CI's `kit` job on a Linux cloud session, so that `make test-kit` and
# swift-format run there (#191). scripts/cloud-setup.sh calls it, as root. Adapted from Ink Tools.
# It takes the toolchain layer of the official Swift image that CI names, since a cloud session
# reaches Docker Hub and not download.swift.org. A second run changes nothing.
#
# Usage: scripts/cloud-swift.sh
set -euo pipefail

# The same image as .github/workflows/validate.yml; scripts/validate.sh compares them.
IMAGE="swift:6.4.4-noble@sha256:e07ac763adda3fdc4ab1ae864b81310cfb4774d08528a8f34b1a26b6072e107f"
# The toolchain's layer in that image's linux/amd64 manifest. A layer's digest is the SHA-256 of its
# archive, so a new image needs a new one.
LAYER_SHA256="9c8833871c83d579cc744fe8a10adccc98d62401b33af8512245bca8cf4ddc1a"
SIGN_IN_URL="https://auth.docker.io/token?service=registry.docker.io&scope=repository:library/swift:pull"
BLOBS_URL="https://registry-1.docker.io/v2/library/swift/blobs"
# What the toolchain needs beyond a cloud session's own packages.
PACKAGES=(make binutils libc6-dev libcurl4-openssl-dev libxml2-dev libz3-dev)
# How long a slow mirror or registry may take before the step ends, inside the cloud's ten minutes for a setup.
PACKAGES_LIMIT=2m
DOWNLOAD_LIMIT=4m
# The file in which Linux names its release.
OS_RELEASE=/etc/os-release
# A test points the install at a fixture folder.
PREFIX="${CLOUD_SWIFT_PREFIX:-/usr/local}"

version=${IMAGE#swift:}
version=${version%%-*}
target="$PREFIX/swift"

say() { echo "cloud-swift: $*"; }
fail() { say "FAIL: $*" >&2; exit 1; }

[[ $(uname -s) == Linux && $(uname -m) == x86_64 ]] || { say "nothing to install: only a Linux x86_64 cloud session needs it"; exit 0; }
if [[ $("$target/usr/bin/swift" --version 2>/dev/null || true) == *"Swift version $version "* ]]; then
  say "Swift $version is installed"
  exit 0
fi
# The layer is the Ubuntu 24.04 build, and another release lacks the libraries it loads.
# shellcheck source=/dev/null
release=$(. "$OS_RELEASE" 2>/dev/null && echo "${VERSION_ID:-}") || true
release=${CLOUD_SWIFT_UBUNTU:-$release}
[[ $release == 24.04 ]] || fail "the pinned toolchain is for Ubuntu 24.04, and this is ${release:-unknown}"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

timeout "$PACKAGES_LIMIT" apt-get update -qq || say "the package index update failed; the install may still find each package"
DEBIAN_FRONTEND=noninteractive timeout "$PACKAGES_LIMIT" apt-get install -y -qq "${PACKAGES[@]}" >"$work/apt.log" 2>&1 \
  || fail "apt-get install: $(tail -1 "$work/apt.log")"

# The registry's anonymous token goes in a file, so no command line carries it.
timeout "$DOWNLOAD_LIMIT" curl -fsSL "$SIGN_IN_URL" \
  | python3 -c 'import json, sys; print("Authorization: Bearer " + json.load(sys.stdin)["token"])' >"$work/header" \
  || fail "Docker Hub gave no pull token"
timeout "$DOWNLOAD_LIMIT" curl -fsSL -H "@$work/header" "$BLOBS_URL/sha256:$LAYER_SHA256" -o "$work/layer.tar.gz" \
  || fail "the toolchain did not download"
echo "$LAYER_SHA256  $work/layer.tar.gz" | sha256sum -c - >/dev/null 2>&1 || fail "the download does not match its SHA-256"

rm -rf "$target"
mkdir -p "$target" "$PREFIX/bin"
tar -C "$target" -xzf "$work/layer.tar.gz" usr || { rm -rf "$target"; fail "the archive did not unpack"; }
ln -sf "$target/usr/bin/swift" "$PREFIX/bin/swift"
[[ $("$PREFIX/bin/swift" --version 2>/dev/null || true) == *"Swift version $version "* ]] || fail "the installed swift does not answer as $version"
say "installed Swift $version"
