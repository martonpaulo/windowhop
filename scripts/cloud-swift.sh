#!/usr/bin/env bash
# Installs the Swift release a project's CI names, on a Linux cloud session, so that its Swift tests and
# swift-format run there (#3119). scripts/cloud-setup.sh calls it, as root. An unchanged copy of
# bench-setup/assets/cloud-swift.sh; the project's own pin is scripts/cloud-swift.conf beside it.
# It takes the toolchain layer of the official Swift image that CI names, since a cloud session
# reaches Docker Hub and not download.swift.org. A second run changes nothing.
#
# scripts/cloud-swift.conf holds two lines:
#   IMAGE="swift:<version>-noble@sha256:<digest>"   the image of CI's workflow, which the project's own check compares
#   LAYER_SHA256="<digest>"                         the toolchain's layer in that image's linux/amd64 manifest;
#                                                   a layer's digest is the SHA-256 of its archive, so a new image needs a new one
#
# Usage: scripts/cloud-swift.sh
set -euo pipefail

# Swift's own list for Ubuntu 24.04 (swift.org, Linux install), without git and unzip, which a session has, and its
# libsqlite3-0 and libncurses the toolchain loads. Without them `swift --version` stops at «libncurses.so.6».
# packages/builds/src/build_laptop.py reads this array, so the installer and the builds' laptop keep one list.
SWIFT_PACKAGES=(binutils gnupg libc6-dev libcurl4-openssl-dev libedit2 libgcc-13-dev libncurses-dev libpython3-dev
  libsqlite3-0 libstdc++-13-dev libxml2-dev libz3-dev pkg-config tzdata zlib1g-dev)
# What the toolchain needs beyond a cloud session's own packages.
PACKAGES=(make "${SWIFT_PACKAGES[@]}")
SIGN_IN_URL="https://auth.docker.io/token?service=registry.docker.io&scope=repository:library/swift:pull"
BLOBS_URL="https://registry-1.docker.io/v2/library/swift/blobs"
# How long a slow mirror or registry may take before the step ends, inside the cloud's ten minutes for a setup.
PACKAGES_LIMIT=2m
DOWNLOAD_LIMIT=4m
# The file in which Linux names its release.
OS_RELEASE=/etc/os-release
# A test points the install at a fixture folder.
PREFIX="${CLOUD_SWIFT_PREFIX:-/usr/local}"
CONF="${CLOUD_SWIFT_CONF:-$(dirname "${BASH_SOURCE[0]}")/cloud-swift.conf}"

say() { echo "cloud-swift: $*"; }
fail() { say "FAIL: $*" >&2; exit 1; }

[[ -f $CONF ]] || fail "$CONF is missing: it holds IMAGE and LAYER_SHA256"
IMAGE=""
LAYER_SHA256=""
# shellcheck source=/dev/null
. "$CONF"
[[ -n $IMAGE && -n $LAYER_SHA256 ]] || fail "$CONF must set IMAGE and LAYER_SHA256"

version=${IMAGE#swift:}
version=${version%%-*}
target="$PREFIX/swift"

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
