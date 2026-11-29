#!/bin/bash
# Executable fixtures for scripts/verify-release-identity.sh's nested-code check (#167). The app is
# a throwaway directory, and a fake `codesign`, `lipo` and `file` answer for it: no signing
# identity, no real release, no network.
set -uo pipefail
cd "$(dirname "$0")/../.."
REPO_ROOT=$PWD

PASSED=0
FAILED=0
check() {
    if [ "$2" = "$3" ]; then
        PASSED=$((PASSED + 1))
    else
        FAILED=$((FAILED + 1))
        echo "FAIL: $1" >&2
        echo "  expected: $3" >&2
        echo "  actual:   $2" >&2
    fi
}

SANDBOX=$(mktemp -d)
trap 'rm -rf "$SANDBOX"' EXIT
mkdir -p "$SANDBOX/bin"

# Answers from <app>/fake/{identifier,team,authority,requirement}; the target is the last
# argument. Nested code (any path under Contents/) fails verification, so the test sees
# whether the script looked at it.
cat >"$SANDBOX/bin/codesign" <<'FAKE'
#!/bin/bash
target=${!#}
case $target in */Contents/*) exit 1 ;; esac
fake=$target/fake
case $1 in
    --verify) exit 0 ;;
    -dvvv)
        {
            echo "Identifier=$(cat "$fake/identifier")"
            echo "CodeDirectory v=20500 size=1 flags=0x10000(runtime) hashes=1+0 location=embedded"
            echo "Authority=$(cat "$fake/authority")"
            echo "TeamIdentifier=$(cat "$fake/team")"
        } >&2
        ;;
    -dr) echo "designated => $(cat "$fake/requirement")" ;;
    -d)
        case $2 in
            --entitlements) ;;
            --extract-certificates=*) cp "$fake/leaf" "${2#--extract-certificates=}0" ;;
            *) exit 1 ;;
        esac
        ;;
    *) exit 1 ;;
esac
FAKE
printf '#!/bin/bash\necho arm64\n' >"$SANDBOX/bin/lipo"
printf '#!/bin/bash\necho "$1: Mach-O 64-bit executable arm64"\n' >"$SANDBOX/bin/file"
chmod +x "$SANDBOX/bin/codesign" "$SANDBOX/bin/lipo" "$SANDBOX/bin/file"
export PATH="$SANDBOX/bin:$PATH"

subject() {
    openssl x509 -inform DER -in Support/ReleaseCertificate.cer -noout -subject \
        -nameopt sep_multiline,utf8,-esc_msb | sed -n "s/^ *$1=//p"
}

# make_app <name> <nested mode>: an app whose main executable the fakes vouch for,
# with one nested helper of the given mode.
make_app() {
    local app="$SANDBOX/$1/WindowHop.app"
    mkdir -p "$app/Contents/MacOS" "$app/Contents/Helpers" "$app/fake"
    printf '#!/bin/sh\n' >"$app/Contents/MacOS/WindowHop"
    chmod 644 "$app/Contents/MacOS/WindowHop" # the fake lipo vouches for it; only the helper is nested code
    printf '#!/bin/sh\n' >"$app/Contents/Helpers/helper"
    chmod "$2" "$app/Contents/Helpers/helper"
    /usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' Support/Info.plist | tr -d '\n' >"$app/fake/identifier"
    tr -d '\n' <Support/ExpectedDesignatedRequirement.txt >"$app/fake/requirement"
    subject CN | tr -d '\n' >"$app/fake/authority"
    subject OU | tr -d '\n' >"$app/fake/team"
    cp Support/ReleaseCertificate.cer "$app/fake/leaf"
    echo "$app"
}
identity() { "$REPO_ROOT/scripts/verify-release-identity.sh" --app "$1" >/dev/null 2>&1; echo $?; }

# Every helper mode with an execute bit is checked, so an unverifiable one fails the release.
for mode in 755 700 750 701; do
    check "nested helper of mode $mode is verified" "$(identity "$(make_app "mode$mode" "$mode")")" 1
done
# A file nobody may execute is data, not code, and is skipped.
check "a non-executable file is skipped" "$(identity "$(make_app mode644 644)")" 0

if [ "$FAILED" -ne 0 ]; then
    echo "verify-release-identity fixtures: $FAILED failed, $PASSED passed" >&2
    exit 1
fi
echo "verify-release-identity fixtures: $PASSED passed"
