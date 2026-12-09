#!/bin/bash
# Writes the packaged build's public metadata into an app bundle's Info.plist:
# the version, the build number, the release date and the packaged commit.
# release.yml is the only caller, and this script is the only writer of
# AppReleaseDate and AppBuildCommit; neither key is ever typed into
# Support/Info.plist (validate.sh enforces that).
#
# The release date is an ISO 8601 calendar date, YYYY-MM-DD. package-app.sh
# passes the packaged commit's committer date (`git log -1 --format=%cs`), so
# rebuilding the same commit stamps the same date.
#
# The packaged commit is HEAD of the Git checkout in the current directory, as
# an 8-digit short hash in AppBuildCommit, which `bench installed` reads to
# tell which commit runs on the Mac (#187). A checkout with uncommitted changes
# to tracked files is refused, so the stamp never names a commit the app does
# not match. Every check runs before the first write: a refused stamp changes
# nothing.
#
# Usage: scripts/stamp-app-metadata.sh <Info.plist> <version> <build> <release-date>
set -euo pipefail

PLIST_BUDDY=${PLIST_BUDDY:-/usr/libexec/PlistBuddy}

if [ "$#" -ne 4 ]; then
    echo "usage: $0 <Info.plist> <version> <build> <release-date>" >&2
    exit 2
fi
PLIST=$1
VERSION=$2
BUILD_NUMBER=$3
RELEASE_DATE=$4

if [ ! -f "$PLIST" ]; then
    echo "error: no Info.plist at $PLIST" >&2
    exit 1
fi
if [ -z "$VERSION" ] || [ -z "$BUILD_NUMBER" ]; then
    echo "error: the version and the build number must not be empty" >&2
    exit 1
fi
if ! [[ "$RELEASE_DATE" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]; then
    echo "error: release date '$RELEASE_DATE' is not YYYY-MM-DD" >&2
    exit 1
fi

if ! BUILD_COMMIT=$(git rev-parse --short=8 HEAD 2>/dev/null); then
    echo "error: $(pwd) is not a Git checkout with a commit; the packaged commit is unknown" >&2
    exit 1
fi
if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
    echo "error: the checkout has uncommitted changes; stamp a build of a commit only" >&2
    exit 1
fi

# set_string KEY VALUE: replaces the key, or adds it when the plist has none.
set_string() {
    if "$PLIST_BUDDY" -c "Print :$1" "$PLIST" >/dev/null 2>&1; then
        "$PLIST_BUDDY" -c "Set :$1 $2" "$PLIST"
    else
        "$PLIST_BUDDY" -c "Add :$1 string $2" "$PLIST"
    fi
}

"$PLIST_BUDDY" -c "Set :CFBundleShortVersionString $VERSION" "$PLIST"
"$PLIST_BUDDY" -c "Set :CFBundleVersion $BUILD_NUMBER" "$PLIST"
set_string AppReleaseDate "$RELEASE_DATE"
set_string AppBuildCommit "$BUILD_COMMIT"
