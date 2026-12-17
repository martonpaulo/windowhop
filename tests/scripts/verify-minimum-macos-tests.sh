#!/bin/bash
# Executable fixtures for scripts/verify-minimum-macos.sh (#201): throwaway bundles around a
# one-line program whose minimum `vtool` rewrites. No app is started and nothing is signed.
set -uo pipefail
cd "$(dirname "$0")/../.."
REPO_ROOT=$PWD

. "$REPO_ROOT/tests/scripts/lib/check.sh"

SANDBOX=$(mktemp -d)
trap 'rm -rf "$SANDBOX"' EXIT
echo 'int main(void) { return 0; }' >"$SANDBOX/main.c"
xcrun clang -mmacosx-version-min=12.0 "$SANDBOX/main.c" -o "$SANDBOX/program"

# binary <minimum> <destination>
binary() {
    mkdir -p "$(dirname "$2")"
    xcrun vtool -set-build-version macos "$1" "$1" -replace -output "$2" "$SANDBOX/program" 2>/dev/null
}
# make_app <name> <plist minimum> <app minimum> <framework minimum> <helper minimum>
make_app() {
    local app="$SANDBOX/$1/Sample.app"
    binary "$3" "$app/Contents/MacOS/Sample"
    binary "$4" "$app/Contents/Frameworks/Kit.framework/Versions/A/Kit"
    binary "$5" "$app/Contents/Frameworks/Kit.framework/Versions/A/Helper"
    /usr/libexec/PlistBuddy -c "Add :CFBundleExecutable string Sample" \
        -c "Add :LSMinimumSystemVersion string $2" "$app/Contents/Info.plist" >/dev/null
    echo "$app"
}
verify() { env -u CI scripts/verify-minimum-macos.sh "$@" 2>&1; }
# expect <label> <wanted exit status> <wanted text> <command...>
expect() {
    local label=$1 wanted=$2 text=$3 output status
    shift 3
    output=$("$@")
    status=$?
    check "$label: status" "$status" "$wanted"
    case $output in *"$text"*) check "$label: message" yes yes ;; *) check "$label: message" "$output" "$text" ;; esac
}

expect 'all at or below 26.0' 0 'minimum macOS: ok (3 Mach-O file(s), at most 26.0)' \
    verify --app "$(make_app good 26.0 26.0 12.0 9.0)"
expect 'the main binary above' 1 'Contents/MacOS/Sample needs macOS 27.0' \
    verify --app "$(make_app main 26.0 27.0 12.0 12.0)"
expect 'a framework above' 1 'Versions/A/Kit needs macOS 26.1' \
    verify --app "$(make_app framework 26.0 26.0 26.1 12.0)"
expect 'a helper above' 1 'Versions/A/Helper needs macOS 27.0' \
    verify --app "$(make_app helper 26.0 26.0 12.0 27.0)"
expect 'LSMinimumSystemVersion above' 1 'Contents/Info.plist (LSMinimumSystemVersion) needs macOS 27.0' \
    verify --app "$(make_app plist 27.0 26.0 12.0 12.0)"
no_key=$(make_app nokey 26.0 26.0 12.0 12.0)
/usr/libexec/PlistBuddy -c 'Delete :LSMinimumSystemVersion' "$no_key/Contents/Info.plist"
expect 'no LSMinimumSystemVersion' 1 'no LSMinimumSystemVersion' verify --app "$no_key"
expect 'a start outside CI is refused' 1 'it runs only in CI' \
    verify --app "$SANDBOX/good/Sample.app" --launch

if [ "$FAILED" -ne 0 ]; then
    echo "verify-minimum-macos fixtures: $FAILED failed, $PASSED passed" >&2
    exit 1
fi
echo "verify-minimum-macos fixtures: $PASSED passed"
