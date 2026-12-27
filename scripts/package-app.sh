#!/usr/bin/env bash
# Canonical packaging script for the owner's macOS apps. Copy it unchanged to
# scripts/package-app.sh in each app; bench-setup alignment reports a drifted copy.
#
# Builds the release binary, assembles <Name>.app with every dynamic framework the build put beside
# the executable embedded (Sparkle and any binary framework target, #648), checks that the packaged
# bundle identifier is the one in Support/Info.plist, signs nested code, then each framework, then
# the app, and archives the bundle with the only Sparkle-safe ZIP tool, ditto.
# An app without updates (no SUFeedURL in Support/Info.plist and no Sparkle.framework in the build)
# and without other frameworks is packaged without a Frameworks folder, and only the app is signed
# (#644); an app that sets SUFeedURL and has no Sparkle.framework fails before anything is signed.
# So does an executable that links an @rpath framework the build did not produce, or one that embeds
# a framework without an rpath to Contents/Frameworks: its Package.swift target sets linkerSettings:
# [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])].
# Every app value comes from Support/Info.plist; nothing here names a product. A String Catalog at
# Support/Localizable.xcstrings is compiled into the bundle; a compiled Localizable table committed
# under Support/*.lproj is refused. The app icon is the Icon Composer file Support/AppIcon.icon,
# compiled with actool into Assets.car and an AppIcon.icns fallback; its two Info.plist keys come
# from actool, so a Support/Info.plist that already sets them is refused. A privacy manifest at
# Support/PrivacyInfo.xcprivacy is copied to Contents/Resources before anything is signed (#641).
#
# Every build is universal, arm64 and x86_64, in one executable that SwiftPM writes, and
# verify-minimum-macos.sh reads the bundle before it is signed: a file that lacks a processor, or
# that needs more than the standard's macOS, stops the build (workbench#2952).
#
# Signing: every build is signed with the keychain's Developer ID Application certificate, which the
# script finds itself (signing_identity in lib/cli.sh, workbench#2970). --identity, else
# DEVELOPER_ID_IDENTITY, a name or a SHA-1, only chooses between several. No other certificate is
# taken, and with none the build stops; only in CI (CI=true) is a test build then ad hoc. One stable
# identity keeps the designated requirement, and with it Keychain access and privacy grants, across
# builds. It signs with --timestamp, which notarization requires and which calls Apple's timestamp
# server, and the hardened runtime (--options runtime), so dyld ignores DYLD_INSERT_LIBRARIES and no
# debugger attaches to an app that something trusts by its signature (#668); --hardened gives both to
# an ad-hoc CI build too. An install target runs --check-signature on the built app before it
# replaces the installed one. A project script that re-signs the app after packaging must keep the
# flags (--preserve-metadata=entitlements,flags); with entitlements alone it drops the runtime. When
# Support/<CFBundleExecutable>.entitlements exists, it signs the app's main executable, never the nested Sparkle code or the framework (#518); without it the app is
# signed with no entitlements, the stable empty set verify-release-identity.sh expects then.
#
# Provisioning profile (workbench#3222), optional: PROVISIONING_PROFILE names one of this team and
# bundle identifier; any other is refused before the build. It becomes Contents/embedded.provisionprofile,
# and Support/<CFBundleExecutable>.provisioned.entitlements, which may name what Apple restricts to a
# profile, signs the app instead. Without a profile macOS does not start an app that names one.
#
# Copies every file in Support/Resources/ to Contents/Resources/ before signing (workbench#2504).
#
# Stamps AppReleaseDate, the release date bench-apple-app-shell's version-and-release-date.md
# requires: the packaged commit's date, or --release-date; AppBuildTime, the commit's ISO 8601 time;
# and AppBuildCommit, the commit's full SHA, which `bench installed` reads (workbench#2551). A tree with
# uncommitted changes to tracked files stamps the SHA with a `-dirty` suffix, as `git describe --dirty`
# writes it, so the stamp never names a commit the app does not match (workbench#3227).
#
# SWIFT_SCRATCH, when set, is SwiftPM's scratch path (--scratch-path); the Makefile sets it to
# .build.noindex, a folder Spotlight does not index (#1517). Unset, SwiftPM uses .build.
#
# Prints the app path and the archive path on stdout, one per line, and everything else on stderr.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib/cli.sh"
cd "$(dirname "$0")/.."


usage() {
  cat <<USAGE
usage: scripts/package-app.sh [options]
       scripts/package-app.sh --check-signature <App.app>
  --output <App.app>      bundle to create (default build/<Name>.app)
  --archive <path.zip>    archive to create (default artifacts/<Name>-<version>.zip)
  --identity <id>         Developer ID Application certificate, by name or SHA-1 (default
                          \$DEVELOPER_ID_IDENTITY, else the only one in the keychain);
                          "-" (ad hoc) only in CI
  --version <X.Y.Z>       short version to stamp (requires --build-number)
  --build-number <N>      build number to stamp (requires --version)
  --release-date <date>   release date to stamp, YYYY-MM-DD (default: the commit date)
  --arch <arch>           build only this architecture, for a test; repeat it for more
                          (default arm64 and x86_64, as every release needs)
  --hardened              secure timestamp and hardened runtime for an ad-hoc CI build too; a
                          Developer ID build always gets them
                          (Support/<Executable>.entitlements, when present, signs the app)
  --force                 replace an existing bundle or archive
  PROVISIONING_PROFILE=<path>  (environment) embed this profile and sign the app with
                          Support/<Executable>.provisioned.entitlements
  --check-signature <App.app>  build nothing: fail unless the app is signed with a
                          Developer ID Application certificate (run before an install)
  --help                  show this help
USAGE
}


app=''
archive=''
identity=${DEVELOPER_ID_IDENTITY:-}
version=''
build_number=''
release_date=''
archs=()
hardened=0
force=0
while [[ $# -gt 0 ]]; do
  case $1 in
    --output) need_value "$@"; app=$2; shift 2 ;;
    --archive) need_value "$@"; archive=$2; shift 2 ;;
    --identity) need_value "$@"; identity=$2; shift 2 ;;
    --version) need_value "$@"; version=$2; shift 2 ;;
    --build-number) need_value "$@"; build_number=$2; shift 2 ;;
    --release-date)
      need_value "$@"
      [[ $2 =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || fail_usage "--release-date needs YYYY-MM-DD, not $2"
      release_date=$2
      shift 2
      ;;
    --arch) need_value "$@"; archs+=("$2"); shift 2 ;;
    --hardened) hardened=1; shift ;;
    --force) force=1; shift ;;
    --check-signature) need_value "$@"; require_developer_id "$2"; exit 0 ;;
    --help) usage; exit 0 ;;
    *) fail_usage "unknown option $1" ;;
  esac
done
if [[ -n $version && -z $build_number || -z $version && -n $build_number ]]; then
  fail_usage '--version and --build-number must be given together'
fi
(( ${#archs[@]} )) || archs=(arm64 x86_64)
identity=$(signing_identity "$identity")

[[ -f $PLIST ]] || { echo "error: $PLIST not found; run this from an app repository" >&2; exit 1; }
read_key() { # $1 key, $2 plist
  "$PLIST_BUDDY" -c "Print :$1" "$2" 2>/dev/null || { echo "error: $2 has no $1" >&2; exit 1; }
}
name=$(read_key CFBundleName "$PLIST")
executable=$(read_key CFBundleExecutable "$PLIST")
bundle_id=$(read_key CFBundleIdentifier "$PLIST")
[[ -n $version ]] || version=$(read_key CFBundleShortVersionString "$PLIST")
[[ -n $build_number ]] || build_number=$(read_key CFBundleVersion "$PLIST")
provisioned_entitlements=Support/$executable.provisioned.entitlements
if [[ -n ${PROVISIONING_PROFILE:-} ]]; then
  require_profile "$PROVISIONING_PROFILE" "$DEVELOPER_TEAM" "$bundle_id"
  [[ -f $provisioned_entitlements ]] || die "$provisioned_entitlements not found; a profile needs it"
fi
app=${app:-build/$name.app}
archive=${archive:-artifacts/$name-$version.zip}

# The catalog is the one source of the Localizable table; a committed compiled copy would go stale.
catalog=Support/Localizable.xcstrings
if [[ -f $catalog ]]; then
  for compiled in Support/*.lproj/Localizable.strings Support/*.lproj/Localizable.stringsdict; do
    if [[ -e $compiled ]]; then
      echo "error: $compiled and $catalog both define the Localizable table; delete $compiled, this script compiles the catalog" >&2
      exit 1
    fi
  done
fi

# The icon's Info.plist keys come from actool. PlistBuddy Merge keeps a key that already exists, so a
# stale CFBundleIconFile or CFBundleIconName in the source plist would win silently.
icon=Support/AppIcon.icon
[[ -d $icon ]] || { echo "error: $icon not found; write icon.json and its Assets/ layers there, check them with ictool and commit them (swift-apps.md, App icon)" >&2; exit 1; }
for key in CFBundleIconFile CFBundleIconName; do
  if "$PLIST_BUDDY" -c "Print :$key" "$PLIST" >/dev/null 2>&1; then
    echo "error: $PLIST sets $key; delete it, actool writes the icon keys from $icon" >&2
    exit 1
  fi
done
minimum=$(read_key LSMinimumSystemVersion "$PLIST")

for existing in "$app" "$archive"; do
  if [[ -e $existing ]]; then
    (( force )) || { echo "error: $existing already exists; pass --force to replace it" >&2; exit 1; }
    rm -rf "$existing"
  fi
done

# Read before the build: SwiftPM may rewrite a tracked Package.resolved, which would mark a clean tree dirty (#3227).
build_commit=''
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  build_commit=$(git rev-parse HEAD 2>/dev/null || true)
  if [[ -n $build_commit ]] && ! git diff --quiet HEAD -- 2>/dev/null; then
    build_commit="$build_commit-dirty"
    echo "The tree has uncommitted changes: AppBuildCommit is marked $build_commit." >&2
  fi
fi
echo "Building $executable $version ($build_number) for ${archs[*]}." >&2
scratch=()
[[ -z ${SWIFT_SCRATCH:-} ]] || scratch=(--scratch-path "$SWIFT_SCRATCH")
build=(swift build -c release --product "$executable" ${scratch[@]+"${scratch[@]}"})
for arch in "${archs[@]}"; do build+=(--arch "$arch"); done
"${build[@]}" >&2
bin_path=$("${build[@]}" --show-bin-path)

mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin_path/$executable" "$app/Contents/MacOS/$executable"
cp "$PLIST" "$app/Contents/Info.plist"
# The privacy manifest is optional; the metadata check reads it from Contents/Resources (#641).
privacy=Support/PrivacyInfo.xcprivacy
if [[ -f $privacy ]]; then
  cp "$privacy" "$app/Contents/Resources/PrivacyInfo.xcprivacy"
fi
# The app's own resource files, such as menu bar icons, are copied as they are (workbench#2504).
if [[ -d Support/Resources ]]; then
  cp -R Support/Resources/. "$app/Contents/Resources/"
fi
for lproj in Support/*.lproj; do
  if [[ -d $lproj ]]; then
    ditto "$lproj" "$app/Contents/Resources/$(basename "$lproj")"
  fi
done
if [[ -f $catalog ]]; then
  xcrun xcstringstool compile "$catalog" --output-directory "$app/Contents/Resources" >&2
  # An entry without a source-language value compiles to nothing, and the tool still exits 0.
  tables=0
  for table in "$app"/Contents/Resources/*.lproj/Localizable.strings; do
    [[ -f $table ]] && tables=$((tables + 1))
  done
  if (( tables == 0 )); then
    echo "error: xcstringstool compiled no Localizable.strings from $catalog; give every entry a value in the source language" >&2
    exit 1
  fi
fi
# actool hands the work to a long-lived ibtoold, which resolves a relative path against the folder
# of whichever call started it, so every path it gets is absolute. One call compiles the icon and any
# asset catalog, because each call writes a whole Assets.car.
absolute() { if [[ $1 == /* ]]; then printf '%s\n' "$1"; else printf '%s/%s\n' "$PWD" "$1"; fi; }
resources=$(absolute "$app/Contents/Resources")
assets=("$PWD/$icon")
if [[ -d Support/Assets.xcassets ]]; then
  assets+=("$PWD/Support/Assets.xcassets")
fi
icon_plist=$(mktemp "${TMPDIR:-/tmp}/package-app-icon.XXXXXX")
trap 'rm -f "$icon_plist"' EXIT
xcrun actool "${assets[@]}" --compile "$resources" --platform macosx \
  --minimum-deployment-target "$minimum" --app-icon AppIcon \
  --output-partial-info-plist "$icon_plist" --errors --warnings >&2
# On a name mismatch actool exits 0 and writes nothing.
if [[ ! -f $resources/Assets.car ]]; then
  echo "error: actool produced no Assets.car from $icon; the .icon must be named AppIcon" >&2
  exit 1
fi
"$PLIST_BUDDY" -c "Merge $icon_plist" "$app/Contents/Info.plist"
rm -f "$icon_plist"

# Every dynamic framework the build put beside the executable is embedded: Sparkle and any binary
# framework target, such as an XCFramework (#648). ditto keeps a framework's symlinks; cp -R flattens
# them and breaks its signature. An app without updates has neither SUFeedURL nor Sparkle (#644).
# shortcut: a framework another product's build left in the shared bin path is embedded too; embed
# what the executable and each embedded framework load (otool -L) if that ever ships one.
frameworks=()
for built in "$bin_path"/*.framework; do
  if [[ -d $built ]]; then
    mkdir -p "$app/Contents/Frameworks"
    ditto "$built" "$app/Contents/Frameworks/$(basename "$built")"
    frameworks+=("$app/Contents/Frameworks/$(basename "$built")")
  fi
done
sparkle=$bin_path/Sparkle.framework
if [[ ! -d $sparkle ]] && "$PLIST_BUDDY" -c "Print :SUFeedURL" "$PLIST" >/dev/null 2>&1; then
  echo "error: Sparkle.framework not found at $sparkle, but $PLIST sets SUFeedURL" >&2
  exit 1
fi
# The executable loads each framework through an @rpath install name, so every one it links must be
# in the bundle, and the bundle needs an LC_RPATH that reaches Contents/Frameworks. SwiftPM gives an
# executable only @loader_path, which is Contents/MacOS here; the app's Package.swift adds the rest.
binary=$app/Contents/MacOS/$executable
# A string regular expression: macOS awk refuses `[^/]` inside a /.../ literal.
linked_frameworks=$(xcrun otool -L "$binary" | awk 'NR > 1 && $1 ~ "^@rpath/[^/]+[.]framework/" {print $1}')
while IFS= read -r linked; do
  linked=${linked#@rpath/}
  linked=${linked%%/*}
  if [[ -n $linked && ! -d $app/Contents/Frameworks/$linked ]]; then
    echo "error: $executable links $linked, but the build put none in $bin_path" >&2
    exit 1
  fi
done <<<"$linked_frameworks"
rpaths=$(xcrun otool -l "$binary" | awk '$1 == "cmd" {rpath = ($2 == "LC_RPATH")} rpath && $1 == "path" {print $2}')
if [[ -d $app/Contents/Frameworks ]] && ! grep -qxE '@(executable|loader)_path/\.\./Frameworks/?' <<<"$rpaths"; then
  echo "error: $executable has no rpath to Contents/Frameworks, so it cannot load the embedded frameworks;" \
    'add linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]' \
    "to its target in Package.swift" >&2
  exit 1
fi

"$PLIST_BUDDY" -c "Set :CFBundleShortVersionString $version" "$app/Contents/Info.plist"
"$PLIST_BUDDY" -c "Set :CFBundleVersion $build_number" "$app/Contents/Info.plist"
if [[ -z $release_date ]] && git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  release_date=$(git log -1 --format=%cs 2>/dev/null || true)
fi
stamp() { # $1 key, $2 string value: Set when the source plist has the key, else Add
  if "$PLIST_BUDDY" -c "Print :$1" "$app/Contents/Info.plist" >/dev/null 2>&1; then
    "$PLIST_BUDDY" -c "Set :$1 $2" "$app/Contents/Info.plist"
  else
    "$PLIST_BUDDY" -c "Add :$1 string $2" "$app/Contents/Info.plist"
  fi
}
if [[ -n $release_date ]]; then
  stamp AppReleaseDate "$release_date"
else
  echo "No Git commit and no --release-date: the bundle carries no AppReleaseDate." >&2
fi
# AppBuildTime, the packaged commit's ISO 8601 time, tells two builds of one day apart in About (workbench#2504).
build_time=''
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  build_time=$(git log -1 --format=%cI 2>/dev/null || true)
fi
[[ -z $build_time ]] || stamp AppBuildTime "$build_time"
# AppBuildCommit, the packaged commit, tells which commit an installed app runs (workbench#2551).
[[ -z $build_commit ]] || stamp AppBuildCommit "$build_commit"

# Keychain items and UserDefaults are keyed by the bundle identifier, so a second one silently
# orphans the user's data. Check it before anything is signed or archived.
packaged_id=$(read_key CFBundleIdentifier "$app/Contents/Info.plist")
if [[ $packaged_id != "$bundle_id" ]]; then
  echo "error: the packaged bundle identifier is $packaged_id, but $PLIST says $bundle_id" >&2
  exit 1
fi

# Which Macs the build runs on, read from the bundle itself before anything is signed (workbench#2952).
scripts/verify-minimum-macos.sh --app "$app" --archs "${archs[*]}" >&2

sign=(codesign --force --sign "$identity")
if (( hardened )) || [[ $identity != - ]]; then
  sign+=(--timestamp --options runtime)
fi
# Nested code first, then each framework, then the app. The version directories are discovered,
# because the letter is each framework's to choose. The nested code is what Sparkle ships (its XPC
# services, Autoupdate and Updater.app); a framework with nested code elsewhere fails the strict
# verification below, which names it.
for framework in ${frameworks[@]+"${frameworks[@]}"}; do
  for version_dir in "$framework"/Versions/*; do
    if [[ -L $version_dir || ! -d $version_dir ]]; then
      continue
    fi
    for nested in "$version_dir"/XPCServices/*.xpc "$version_dir/Autoupdate" "$version_dir/Updater.app"; do
      if [[ -e $nested ]]; then
        "${sign[@]}" "$nested" >&2
      fi
    done
  done
  "${sign[@]}" "$framework" >&2
done
app_entitlements=()
if [[ -f Support/$executable.entitlements ]]; then
  app_entitlements=(--entitlements "Support/$executable.entitlements")
fi
if [[ -n ${PROVISIONING_PROFILE:-} ]]; then
  cp "$PROVISIONING_PROFILE" "$app/Contents/embedded.provisionprofile"
  app_entitlements=(--entitlements "$provisioned_entitlements")
fi
# The +-form keeps an empty array legal under set -u in Bash 3.2.
"${sign[@]}" ${app_entitlements[@]+"${app_entitlements[@]}"} "$app" >&2
codesign --verify --deep --strict "$app" >&2

mkdir -p "$(dirname "$archive")"
ditto -c -k --keepParent "$app" "$archive" >&2
echo "Packaged $name $version ($build_number), released ${release_date:-undated}, identity $identity." >&2
printf '%s\n%s\n' "$app" "$archive"
