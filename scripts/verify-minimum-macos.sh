#!/usr/bin/env bash
# Canonical check of which Macs a packaged app runs on (windowhop#201, workbench#2952): macOS --max
# and later, on every processor of --archs. Copy it unchanged to scripts/verify-minimum-macos.sh in
# each app; bench-setup alignment reports a drifted copy. package-app.sh runs it on every build and
# verify-release-identity.sh on the signed one, so no release needs more than the standard allows.
#
# Reads the bundle, never the build settings, because a dependency or a setting can raise the
# minimum, or drop a processor, unseen:
#   - LSMinimumSystemVersion of the app (required) and of every nested bundle that has one;
#   - the minimum in the load commands of every Mach-O file, for each architecture: the main
#     binary, the embedded frameworks, their helpers and any embedded tool;
#   - the architectures of every one of those files, from `lipo -archs`.
# A Mach-O file with no readable minimum fails, and so does a bundle with no Mach-O file.
#
# --launch also starts the app and requires its process to stay up for --seconds. It shows the
# app on screen, so it runs only where CI=true; run it on a machine of the --max macOS version.
#
# Prints one `minimum macOS: ok` line on stdout and everything else on stderr, with one line per
# Mach-O file that names its architectures and minimums.
set -euo pipefail

usage() {
  cat <<USAGE
usage: scripts/verify-minimum-macos.sh --app <App.app> [options]
  --max <X.Y>      the highest minimum allowed (default 26.0)
  --archs <list>   the architectures every file must have (default "arm64 x86_64"); a test build
                   for one processor names that one
  --launch         also start the app and require it to stay up (CI only)
  --seconds <N>    how long it must stay up (default 10)
  --help           show this help
USAGE
}
. "$(dirname "${BASH_SOURCE[0]}")/lib/cli.sh"

app=''
max=26.0
archs='arm64 x86_64'
launch=0
seconds=10
while [[ $# -gt 0 ]]; do
  case $1 in
    --app) need_value "$@"; app=$2; shift 2 ;;
    --max) need_value "$@"; max=$2; shift 2 ;;
    --archs) need_value "$@"; archs=$2; shift 2 ;;
    --seconds) need_value "$@"; seconds=$2; shift 2 ;;
    --launch) launch=1; shift ;;
    --help) usage; exit 0 ;;
    *) fail_usage "unknown option $1" ;;
  esac
done
[[ -n $app ]] || fail_usage '--app is required'
[[ -d $app/Contents ]] || die "$app is not an app bundle"
[[ $max =~ ^[0-9]+(\.[0-9]+)*$ ]] || fail_usage "--max is not a version: $max"
[[ $seconds =~ ^[0-9]+$ ]] || fail_usage "--seconds is not a whole number: $seconds"

[[ $archs =~ ^[a-z0-9_]+(\ [a-z0-9_]+)*$ ]] || fail_usage "--archs is not a list of architectures: $archs"

failures=0
problem() { echo "minimum macOS: $1" >&2; failures=$((failures + 1)); }

# Succeeds when version $1 is at most $max, comparing number by number (9.0 < 26.0).
allowed() {
  awk -v a="$1" -v b="$max" 'BEGIN {
    n = split(a, x, "."); m = split(b, y, "."); if (m > n) n = m
    for (i = 1; i <= n; i++) if (x[i] + 0 != y[i] + 0) exit (x[i] + 0 > y[i] + 0)
  }'
}
check() { # $1 what, $2 its minimum
  if [[ ! $2 =~ ^[0-9]+(\.[0-9]+)*$ ]]; then
    problem "$1 has an unreadable minimum: $2"
  elif ! allowed "$2"; then
    problem "$1 needs macOS $2, above $max"
  fi
}

declared=$("$PLIST_BUDDY" -c 'Print :LSMinimumSystemVersion' "$app/Contents/Info.plist" 2>/dev/null || true)
[[ -n $declared ]] || problem 'the app has no LSMinimumSystemVersion'

while IFS= read -r -d '' plist; do
  value=$("$PLIST_BUDDY" -c 'Print :LSMinimumSystemVersion' "$plist" 2>/dev/null || true)
  if [[ -n $value ]]; then check "${plist#"$app"/} (LSMinimumSystemVersion)" "$value"; fi
done < <(find "$app" -type f -name Info.plist -print0)

binaries=0
while IFS= read -r -d '' file; do
  [[ $(file -b "$file") == *Mach-O* ]] || continue
  binaries=$((binaries + 1))
  # One minimum per architecture. LC_BUILD_VERSION calls it `minos`; the older
  # LC_VERSION_MIN_MACOSX calls it `version`, a word LC_BUILD_VERSION also uses for its tools.
  listing=$(vtool -show-build "$file" 2>/dev/null || true)
  present=$(lipo -archs "$file" 2>/dev/null | xargs || true)
  slices=$(wc -w <<<"$present" | tr -d ' ')
  for arch in $archs; do
    [[ " $present " == *" $arch "* ]] || problem "${file#"$app"/} has no $arch code, only: ${present:-none}"
  done
  minimums=$(printf '%s\n' "$listing" | awk '
    $1 == "cmd" { old = ($2 == "LC_VERSION_MIN_MACOSX") }
    $1 == "minos" || (old && $1 == "version") { print $2 }')
  found=$(printf '%s' "$minimums" | grep -c . || true)
  if [[ $found -eq 0 || $found -lt $slices ]]; then
    problem "${file#"$app"/} has no readable minimum for every architecture"
  fi
  echo "${file#"$app"/}: $present, minimum macOS $(xargs <<<"$minimums")" >&2
  for value in $minimums; do check "${file#"$app"/}" "$value"; done
done < <(find "$app" -type f -print0)
[[ $binaries -gt 0 ]] || problem 'the app holds no Mach-O file'

[[ $failures -eq 0 ]] || die "$failures problem(s); $app must run on macOS $max, for $archs"

if (( launch )); then
  [[ ${CI:-} == true ]] || die '--launch shows the app on screen; it runs only in CI'
  name=$("$PLIST_BUDDY" -c 'Print :CFBundleExecutable' "$app/Contents/Info.plist")
  executable="$(cd "$app" && pwd -P)/Contents/MacOS/$name"
  # Launch Services, as a person's double-click does: it refuses an app whose
  # LSMinimumSystemVersion is above the running system.
  open -n -g "$app" || die "macOS $(sw_vers -productVersion) refused to open $app"
  pid=''
  for (( waited = 0; waited < 20; waited++ )); do
    pid=$(pgrep -f -x "$executable" | head -n 1 || true)
    [[ -z $pid ]] || break
    sleep 1
  done
  [[ -n $pid ]] || die "$name did not start within 20 s"
  for (( up = 0; up < seconds; up++ )); do
    kill -0 "$pid" 2>/dev/null || die "$name stopped ${up} s after its start"
    sleep 1
  done
  kill "$pid"
  echo "$name stayed up for $seconds s on macOS $(sw_vers -productVersion)" >&2
fi

echo "minimum macOS: ok ($binaries Mach-O file(s), at most $max, for $archs)"
