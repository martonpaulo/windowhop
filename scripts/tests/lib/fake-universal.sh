# shellcheck shell=bash
# The tools verify-minimum-macos.sh reads an app with, faked for the script fixtures: they vouch for
# every file as one Mach-O that runs on both processors and on macOS 26.0. Its own rules are tested in
# Workbench, which owns the script.
fake_universal_tools() { # $1 the folder of the fake commands
    printf '#!/bin/bash\necho x86_64 arm64\n' >"$1/lipo"
    printf '#!/bin/bash\necho "${!#}: Mach-O universal binary with 2 architectures"\n' >"$1/file"
    printf '#!/bin/bash\nprintf "      cmd LC_BUILD_VERSION\\n    minos 26.0\\n%%.0s" 1 2\n' >"$1/vtool"
    chmod +x "$1/lipo" "$1/file" "$1/vtool"
}
