#!/usr/bin/env bash
# Repository validation: invariants that must hold for every commit and release.
# Run from the repository root. Exits non-zero with an explanation on violation.
#
# Strict mode, but every check reports instead of aborting: a check runs as an `if`
# condition, and a substitution that may legitimately find nothing (a missing plist key,
# a grep with no match, `head` closing a pipe early) ends in `|| true`, so the empty value
# reaches the check that explains it and the remaining checks still run.
set -euo pipefail
cd "$(dirname "$0")/.."

failures=0
fail() { echo "FAIL: $1"; failures=$((failures + 1)); }
pass() { echo "  ok: $1"; }

# PlistBuddy is macOS's; on Linux the same commands go to scripts/linux/PlistBuddy (#191).
PLIST_BUDDY=/usr/libexec/PlistBuddy
[ -x "$PLIST_BUDDY" ] || PLIST_BUDDY=$PWD/scripts/linux/PlistBuddy
export PLIST_BUDDY

TRACKED=$(git ls-files)

# --- product identity -------------------------------------------------------
if grep -rn "com\.martonpss\|com\.lwouis\|lwouis\.alt-tab" $TRACKED 2>/dev/null | grep -v "^UPSTREAM.md\|^docs/"; then
    fail "obsolete bundle identifier found in tracked files"
else
    pass "no obsolete bundle identifiers"
fi
# The identifier before #43 survives only where the one-time settings copy reads
# its domain and in its frozen row of product.json, which keeps a rename off it;
# CHANGELOG.md keeps the history as it was released.
if grep -n "com\.perso\." $TRACKED 2>/dev/null \
    | grep -v "^CHANGELOG.md:\|^product.json:\|^Sources/WindowHopKit/LegacyDomainMigration.swift:"; then
    fail "the pre-#43 bundle identifier appears outside LegacyDomainMigration.swift"
else
    pass "the pre-#43 bundle identifier appears only in the settings migration"
fi
if [ "$("$PLIST_BUDDY" -c 'Print :CFBundleIdentifier' Support/Info.plist)" = "com.martonpaulo.windowhop" ]; then
    pass "bundle identifier is com.martonpaulo.windowhop"
else
    fail "Support/Info.plist bundle identifier is not com.martonpaulo.windowhop"
fi
# Code reads the identifier at runtime (Bundle.main.bundleIdentifier, #98); only
# Support/ and the identity checks in scripts/ carry the value.
BUNDLE_ID=$("$PLIST_BUDDY" -c 'Print :CFBundleIdentifier' Support/Info.plist || true)
if grep -rnF "$BUNDLE_ID" Sources/ Tests/ 2>/dev/null; then
    fail "bundle identifier literal found in Sources/ or Tests/; read Bundle.main.bundleIdentifier"
else
    pass "no bundle identifier literal in Sources/ or Tests/"
fi

# --- no private API, no capture outside the preview subsystem ----------------
if grep -rn "_silgen_name\|SLPSPostEvent\|_SLPSSetFront\|CGSSetSymbolicHotKey\|_AXUIElementGetWindow\|_AXUIElementCreateWithRemoteToken" Sources/ 2>/dev/null | grep -v "^\S*:[0-9]*: *///" | grep -v "^\S*:[0-9]*: *//"; then
    fail "private API reference found in Sources/"
else
    pass "no private APIs"
fi
# legacy capture APIs are banned everywhere; ScreenCaptureKit is sanctioned only
# inside the session-scoped preview subsystem
if grep -rn "CGWindowListCreateImage\|CGDisplayStream" Sources/ 2>/dev/null; then
    fail "legacy screen-capture API found in Sources/"
else
    pass "no legacy screen capture"
fi
if grep -rln "ScreenCaptureKit\|SCShareableContent\|SCScreenshotManager" Sources/ 2>/dev/null \
    | grep -v "Sources/WindowHopCapture/PreviewProvider.swift"; then
    fail "ScreenCaptureKit used outside WindowHopCapture/PreviewProvider.swift"
else
    pass "ScreenCaptureKit confined to the preview provider"
fi
# a test suite named without a path leaks a plist into ~/Library/Preferences that no
# teardown can remove; TestDefaults puts every test suite under $TMPDIR (#129)
if grep -rn "UserDefaults(suiteName\|windowhop-tests-" Tests/ 2>/dev/null \
    | grep -v "^Tests/WindowHopTestSupport/TestDefaults.swift:"; then
    fail "a test makes a UserDefaults suite outside TestDefaults"
else
    pass "test UserDefaults suites confined to TestDefaults"
fi
# an app or harness suite named without a path leaks a plist into ~/Library/Preferences;
# every file in Sources/ that makes a suite names it through ScratchDefaults (#184), but for
# Workbench's shared OffscreenPictures.swift, whose suite is a file in a temporary folder of its own
leaky_sources="$(grep -rl "UserDefaults(suiteName" Sources/ 2>/dev/null | grep -v '/OffscreenPictures.swift$' | xargs grep -L "ScratchDefaults.suiteName" 2>/dev/null || true)"
if [[ -n "$leaky_sources" ]]; then
    echo "$leaky_sources"
    fail "a source makes a UserDefaults suite without ScratchDefaults"
else
    pass "source UserDefaults suites named through ScratchDefaults"
fi
# WindowHopKit holds the pure rules: value-type frameworks only (docs/patterns.md, Kit import
# contract), and no AX, workspace or capture reference even through a transitive import
KIT_IMPORTS='^(Foundation|CoreGraphics|Observation|Synchronization)$'
if grep -rhE "^[[:space:]]*(@[A-Za-z_]+[[:space:]]+)*import[[:space:]]" Sources/WindowHopKit/ 2>/dev/null \
    | sed -E 's/^.*import[[:space:]]+(class |struct |enum |protocol |func |var |let |typealias )?//; s/[.[:space:]].*$//' \
    | sort -u | grep -vE "$KIT_IMPORTS"; then
    fail "WindowHopKit imports a framework outside its allowlist"
else
    pass "WindowHopKit imports only its allowlisted frameworks"
fi
if grep -rn "AXUIElement\|AXObserver\|NSWorkspace\|ScreenCaptureKit" Sources/WindowHopKit/ 2>/dev/null \
    | grep -v "^\S*:[0-9]*: *//"; then
    fail "WindowHopKit references AX, NSWorkspace or ScreenCaptureKit"
else
    pass "WindowHopKit has no AX, workspace or capture references"
fi
if grep -rn "AppCenter\|analytics\|telemetry" Sources/ --include="*.swift" 2>/dev/null | grep -iv "no telemetry\|telemetry, no\|no analytics"; then
    fail "telemetry reference found in Sources/"
else
    pass "no telemetry"
fi

# --- String Catalog (#99) -----------------------------------------------------
# English only: one catalog, which package-app.sh compiles into the app. Whether it matches
# the sources needs a compiler build, so `make strings-check` owns that check.
if [ "$(find Support -name '*.xcstrings')" = "Support/Localizable.xcstrings" ] \
    && [ -z "$(find Support -name '*.lproj')" ]; then
    pass "one English String Catalog and no compiled table"
else
    fail "Support/ must hold Localizable.xcstrings and no *.lproj; packaging compiles the catalog"
fi

# VoiceOver already says "image" for the .isImage trait, so a label never repeats it (#210)
redundant_labels="$(grep -rniE 'accessibilityLabel\("(a |the )?(picture|image|photo|icon) of' Sources || true)"
if [ -z "$redundant_labels" ]; then
    pass "no accessibility label names its own kind"
else
    fail "an accessibility label starts with Picture of, Image of, Photo of or Icon of; VoiceOver says the kind: $redundant_labels"
fi

# --- privacy manifest and encryption (#186) -----------------------------------
if python3 - <<'PY'
import plistlib, sys
manifest = plistlib.load(open("Support/PrivacyInfo.xcprivacy", "rb"))
info = plistlib.load(open("Support/Info.plist", "rb"))
apis = {entry["NSPrivacyAccessedAPIType"] for entry in manifest["NSPrivacyAccessedAPITypes"]}
sys.exit(not (manifest["NSPrivacyTracking"] is False and manifest["NSPrivacyCollectedDataTypes"] == []
              and apis == {"NSPrivacyAccessedAPICategoryUserDefaults"}
              and info.get("ITSAppUsesNonExemptEncryption") is False))
PY
then
    pass "the privacy manifest declares no tracking and no collected data, and the app no non-exempt encryption"
else
    fail "Support/PrivacyInfo.xcprivacy or ITSAppUsesNonExemptEncryption is wrong (#186)"
fi

# --- updater configuration ---------------------------------------------------
for key in SUFeedURL SUPublicEDKey SUEnableAutomaticChecks; do
    if "$PLIST_BUDDY" -c "Print :$key" Support/Info.plist >/dev/null 2>&1; then
        pass "Info.plist has $key"
    else
        fail "Info.plist missing $key"
    fi
done
FEED=$("$PLIST_BUDDY" -c 'Print :SUFeedURL' Support/Info.plist 2>/dev/null || true)
SITE_FEED="https://$(tr -d '[:space:]' < site/CNAME)/appcast.xml"
if [ "$FEED" = "$SITE_FEED" ]; then
    pass "the app reads its updates from the site ($SITE_FEED)"
else
    fail "SUFeedURL is $FEED; the site serves the feed at $SITE_FEED (#190)"
fi
# WindowHop 2.6.0 and older read this committed file from raw.githubusercontent.com, and the deploy
# serves the same file at the new address, so it stays at the root for good.
if [ -f appcast.xml ] && grep -qF 'git show FETCH_HEAD:appcast.xml' .github/workflows/deploy.yml; then
    pass "one appcast.xml serves the old address and the site"
else
    fail "appcast.xml must stay at the root, and deploy.yml must serve main's newest copy (#190)"
fi

# The About credit (#153) is two lines, the owner's first and AltTab's origin
# second; the README's licence section repeats both, links aside.
CREDIT=$("$PLIST_BUDDY" -c 'Print :NSHumanReadableCopyright' Support/Info.plist 2>/dev/null || true)
README_TEXT=$(sed -e 's/\[\([^]]*\)\]([^)]*)/\1/g' -e 's/\\$//' README.md)
CREDIT_1=$(printf '%s\n' "$CREDIT" | sed -n 1p)
CREDIT_2=$(printf '%s\n' "$CREDIT" | sed -n 2p)
if printf '%s\n' "$CREDIT_1" | grep -Eq '^© [0-9]{4} Marton Paulo\. Licensed under GPL-3\.0\.$' \
    && [ "$CREDIT_2" = 'Originally based on AltTab by lwouis and contributors.' ] \
    && printf '%s\n' "$README_TEXT" | grep -Fxq "$CREDIT_1" \
    && printf '%s\n' "$README_TEXT" | grep -Fxq "$CREDIT_2"; then
    pass "About credit is the two-line form and the README repeats it"
else
    fail "NSHumanReadableCopyright must be the two-line credit, repeated in README.md's licence section"
fi

# the release date and the packaged commit are stamped by scripts/package-app.sh, never typed into the source Info.plist
for stamped_key in AppReleaseDate AppBuildCommit AppBuildTime CFBundleIconFile CFBundleIconName; do
    if "$PLIST_BUDDY" -c "Print :$stamped_key" Support/Info.plist >/dev/null 2>&1; then
        fail "Support/Info.plist must not contain $stamped_key; packaging stamps it"
    else
        pass "$stamped_key is left to packaging"
    fi
done

# "Report a Bug…" prefills these bug-report inputs by id (WindowHopKit/ProjectLinks.swift);
# renaming one would silently drop the prefill
for field_id in version system; do
    if grep -qE "^[[:space:]]*id: $field_id[[:space:]]*$" .github/ISSUE_TEMPLATE/bug_report.yml; then
        pass "bug report form declares id: $field_id"
    else
        fail "bug_report.yml no longer declares id: $field_id, which ProjectLinks.issueReport prefills"
    fi
done

# --- appcast/release metadata consistency ------------------------------------
if [ -f appcast.xml ]; then
    if grep -q "sparkle:edSignature=" appcast.xml && grep -q "https://github.com/martonpaulo/windowhop/releases/download/" appcast.xml; then
        pass "appcast entries are signed and point at GitHub Releases"
    else
        fail "appcast.xml missing edSignature or GitHub release URLs"
    fi
    # The macOS floor has one owner, LSMinimumSystemVersion, and make-appcast.sh
    # copies it into every new entry. The newest entry may therefore never
    # advertise a floor above it. It may sit below it between raising the floor
    # and the next release, because that entry describes the previous build;
    # older entries keep their own floor so older systems keep their last release.
    BUNDLE_FLOOR=$("$PLIST_BUDDY" -c 'Print :LSMinimumSystemVersion' Support/Info.plist || true)
    NEWEST_FLOOR=$(grep -o '<sparkle:minimumSystemVersion>[^<]*' appcast.xml | head -1 | cut -d'>' -f2 || true)
    # prints -1, 0 or 1 comparing dotted versions numerically
    FLOOR_ORDER=$(awk -v a="$NEWEST_FLOOR" -v b="$BUNDLE_FLOOR" 'BEGIN {
        n = split(a, x, "."); m = split(b, y, ".")
        for (i = 1; i <= (n > m ? n : m); i++) {
            if (x[i] + 0 < y[i] + 0) { print -1; exit }
            if (x[i] + 0 > y[i] + 0) { print 1; exit }
        }
        print 0 }')
    if [ -z "$NEWEST_FLOOR" ]; then
        fail "newest appcast entry has no minimumSystemVersion"
    elif [ "$FLOOR_ORDER" = "1" ]; then
        fail "newest appcast floor ($NEWEST_FLOOR) is above LSMinimumSystemVersion ($BUNDLE_FLOOR)"
    else
        pass "newest appcast floor ($NEWEST_FLOOR) is consistent with LSMinimumSystemVersion ($BUNDLE_FLOOR)"
    fi
fi

# --- documentation/release synchronization ----------------------------------
VERSION=$("$PLIST_BUDDY" -c 'Print :CFBundleShortVersionString' Support/Info.plist || true)
# CFBundleVersion is derived as MAJOR*10000 + MINOR*100 + PATCH; release.yml refuses a
# tag whose plist disagrees, which is too late to find out (the v2.3.1 tag, #130).
BUILD=$("$PLIST_BUDDY" -c 'Print :CFBundleVersion' Support/Info.plist || true)
IFS=. read -r V_MAJOR V_MINOR V_PATCH <<<"$VERSION"
DERIVED_BUILD=$((10#${V_MAJOR:-0} * 10000 + 10#${V_MINOR:-0} * 100 + 10#${V_PATCH:-0}))
if [ "$BUILD" = "$DERIVED_BUILD" ]; then
    pass "CFBundleVersion $BUILD is derived from version $VERSION"
else
    fail "CFBundleVersion ($BUILD) is not $DERIVED_BUILD, the build derived from version $VERSION"
fi
# The README no longer advertises a download (the GitHub About carries the site), so the
# document that must track the shipped version is the changelog. The canonical
# scripts/release-notes.sh --check owns its shape: one `## [Unreleased]` above every
# `## [X.Y.Z] - YYYY-MM-DD` heading, and the newest version equal to $VERSION (#134).
if scripts/release-notes.sh --check >/dev/null; then
    pass "CHANGELOG passes release-notes.sh --check"
else
    fail "CHANGELOG fails scripts/release-notes.sh --check"
fi
CHANGELOG_VERSION=$(grep -oE '^## \[[0-9]+\.[0-9]+\.[0-9]+\]' CHANGELOG.md | head -1 | tr -d '#[] ' || true)

# 3.0.0, the release the page offers, runs on Apple silicon only, so the texts that name the processor
# change with the next release and not before it (#212).
if [ "$VERSION" != 3.0.0 ]; then
    if git grep -nE 'Apple [Ss]ilicon (Mac|\(M1)|needs Apple silicon|on Apple Silicon|You have an Intel Mac|>Apple silicon, macOS|not run on Intel' -- README.md site-source; then
        fail "these still ask for Apple silicon; $VERSION runs on macOS 26 or later, on Apple silicon or Intel"
    else
        pass "the README and the site offer $VERSION for Apple silicon and Intel"
    fi
    # The search and the ⌥ of a tile's letter are new after 3.0.0 as well (#208).
    if git grep -nE 'release after 3|in a later version|search windows by typing today|and window search|with search and some|<td>The letter on a tile' -- README.md site-source; then
        fail "these say that $VERSION has no search, or that a letter alone picks a tile; docs/website.md has the new texts"
    else
        pass "the README and the site describe the search"
    fi
fi

MARKDOWN_FILES=$(git ls-files '*.md')

# A screenshot is in use when Markdown links it or the site names it, as a src
# or as a srcset candidate (the narrower widths appear nowhere else).
while IFS= read -r screenshot; do
    [ -n "$screenshot" ] || continue
    site_path=${screenshot#site/}
    if grep -qF "($screenshot)" $MARKDOWN_FILES \
        || grep -qF -e "\"/$site_path\"" -e "/$site_path " -e "\"$site_path\"" -e "$site_path " \
            site/index.html site/help/index.html site/alttab-alternative/index.html; then
        :
    else
        fail "unreferenced screenshot is tracked: $screenshot"
    fi
done < <(find site/screenshots -type f -print 2>/dev/null | sort || true)

if [ "$failures" -eq 0 ]; then
    pass "Markdown local links and tracked screenshots are synchronized"
fi

# --- GitHub Pages site -------------------------------------------------------
# scripts/validate-site.sh is Workbench's canonical copy and stays byte-identical. It checks
# every page under site/ as one set: the CNAME host, canonical URL, og:url, sitemap entry and
# noindex per page, title and description parity, unique titles, header and footer links,
# external links, local references, breadcrumbs, and the deploy's asset-version step
# (scripts/version-site-assets.sh, #152). --generated names what only the deploy
# writes. WindowHop's own site rules live here, in a subshell that stops at its first
# violation (#134).
if scripts/validate-site.sh --generated release-notes/; then
    pass "GitHub Pages site (canonical checks)"
else
    fail "GitHub Pages site failed the canonical checks"
fi

windowhop_site_checks() (
    set -euo pipefail
    required=(
      site/index.html
      site/help/index.html
      site/alttab-alternative/index.html
      site/privacy/index.html
      site/410.html
      site/styles/main.css
      site/styles/accent.css
      site/styles/site.css
      site/scripts/main.js
      site/scripts/demo.js
      site/.site-library.json
      site-source/site.json
      site/assets/app-icon.png
      site/favicon.ico
      site/favicon-192.png
      site/apple-touch-icon.png
      site/social-card.jpg
      site/.nojekyll
      site/CNAME
      site/robots.txt
      site/sitemap.xml
      site/404.html
    )
    for path in "${required[@]}"; do
      test -f "$path" || { echo "missing GitHub Pages file: $path" >&2; exit 1; }
    done

    grep -Fxq "windowhop.martonpaulo.com" site/CNAME || {
      echo "site/CNAME does not name the published host" >&2
      exit 1
    }

    # Link destinations and the displayed version live in the HTML, so the page works
    # without scripts; Support/Info.plist is the one source they must match.
    # Every published page, and the ones search engines index (all but the 404).
    pages=(site/index.html site/help/index.html site/alttab-alternative/index.html site/privacy/index.html site/404.html site/410.html)
    indexed=(site/index.html site/help/index.html site/alttab-alternative/index.html site/privacy/index.html)
    if grep -n 'href="#"' "${pages[@]}"; then
      echo "website has a link without a destination (href=\"#\")" >&2
      exit 1
    fi

    VERSION=$("$PLIST_BUDDY" -c 'Print :CFBundleShortVersionString' Support/Info.plist)
    # The download is the DMG itself (#35). Releases also publish an Installer.zip that
    # wraps it; the site does not link that one.
    DOWNLOAD_URL="https://github.com/martonpaulo/windowhop/releases/latest/download/WindowHop-$VERSION.dmg"
    downloads=$(grep -hoE 'href="[^"]*/releases/[^"]*/download/[^"]*"' "${pages[@]}" || true)
    test -n "$downloads" || { echo "website has no download link" >&2; exit 1; }
    while IFS= read -r href; do
      test "$href" = "href=\"$DOWNLOAD_URL\"" || {
        echo "website download link does not match version $VERSION: $href" >&2
        exit 1
      }
    done <<< "$downloads"
    # Structured data names the same file as the buttons.
    grep -Fq "\"downloadUrl\": \"$DOWNLOAD_URL\"" site/index.html || {
      echo "website JSON-LD downloadUrl is not $DOWNLOAD_URL" >&2
      exit 1
    }
    # The deploy fills this element with the download total (scripts/render-download-count.sh);
    # the committed page keeps it empty and hidden so a failed count shows nothing.
    grep -Fq '<p class="hero-stats" id="hero-stats" hidden></p>' site/index.html || {
      echo "website is missing the empty, hidden hero-stats element" >&2
      exit 1
    }
    grep -Fq '<p class="download-count" id="download-count" hidden></p>' site/index.html || {
      echo "website is missing the empty, hidden download-count element" >&2
      exit 1
    }
    # The release-notes button opens the site's own notes page for this version
    # (#128), which the deploy renders from CHANGELOG.md.
    notes=$(grep -hoE 'href="/release-notes/[0-9][^"]*"' "${pages[@]}" || true)
    test -n "$notes" || { echo "website has no release-notes link" >&2; exit 1; }
    while IFS= read -r href; do
      test "$href" = "href=\"/release-notes/$VERSION/\"" || {
        echo "website release-notes link does not match version $VERSION: $href" >&2; exit 1; }
    done <<< "$notes"
    while IFS= read -r span; do
      test "$span" = "<span data-site-version>$VERSION</span>" || {
        echo "website version does not match Support/Info.plist ($VERSION): $span" >&2
        exit 1
      }
    done < <(grep -hoE '<span data-site-version>[^<]*</span>' "${pages[@]}")

    for marker in 'id="features"' 'id="download"' 'id="install"' 'id="help"' "href=\"$DOWNLOAD_URL\"" \
                  'prefers-color-scheme: dark' 'prefers-reduced-motion: reduce' \
                  'rel="author noopener">Marton Paulo<' \
                  'Download WindowHop <span data-site-version>' 'a[href^="http"]:not([data-site])::after' \
                  'id="alttab-alternative"' 'id="demo"'; do
      grep -R -Fq "$marker" "${indexed[@]}" site/styles/main.css site/styles/site.css || {
        echo "website is missing required marker: $marker" >&2
        exit 1
      }
    done
    # A selector left without its block runs into the next at-rule once comments are
    # dropped, and the browser discards both: `@keyframes rise` vanished that way (#133).
    # Every rule prelude (the text before a `{`) that holds `@` after its first
    # character is such a selector. Comments become their newlines so lines stay true.
    python3 - $(find site -name '*.css' | sort) <<'PY' || exit 1
import re, sys
failed = False
for path in sys.argv[1:]:
    text = re.sub(r"/\*.*?\*/", lambda m: "\n" * m.group(0).count("\n"), open(path).read(), flags=re.S)
    start = 0
    for index, char in enumerate(text):
        if char in "};":
            start = index + 1
        elif char == "{":
            prelude = text[start:index]
            stripped = prelude.strip()
            if "@" in stripped[1:]:
                line = text.count("\n", 0, start + len(prelude) - len(prelude.lstrip())) + 1
                print(f"{path}:{line}: a rule's selector runs into an at-rule: {' '.join(stripped.split())}", file=sys.stderr)
                failed = True
            start = index + 1
    # A block left open swallows every later rule, as a cut-short rule in site.css did (#158).
    depth = 0
    for char in text:
        depth += {"{": 1, "}": -1}.get(char, 0)
        if depth < 0:
            break
    if depth:
        print(f"{path}: its braces do not balance ({'an extra }' if depth < 0 else f'{depth} block(s) left open'})", file=sys.stderr)
        failed = True
sys.exit(1 if failed else 0)
PY
    # The outward-link arrow is a currentColor background behind a mask; forced colours
    # repaint that background as Canvas, and `none` paints it in the author's colour,
    # white on the light Canvas for the download button. Only preserve-parent-color keeps
    # the link's own forced colour (#178). The shared library carries the rule.
    python3 - site/styles/main.css <<'PY' || exit 1
import re, sys
text = re.sub(r"/\*.*?\*/", "", open(sys.argv[1]).read(), flags=re.S)
block = re.search(r'a\[href\^="http"\]:not\(\[data-site\]\)::after\s*\{([^}]*)\}', text)
if not block or not re.search(r"forced-color-adjust\s*:\s*preserve-parent-color", block.group(1)):
    print(f'{sys.argv[1]}: the outward-link rule lacks forced-color-adjust: preserve-parent-color, so forced colours hide the arrow', file=sys.stderr)
    sys.exit(1)
PY
    # About (#123) and the site keep the AltTab credit as text; a bare "AltTab on GitHub"
    # link read as WindowHop's own repository.
    if grep -Fq 'AltTab on GitHub' "${pages[@]}"; then
      echo "website links \"AltTab on GitHub\" on its own; keep the credit as text" >&2
      exit 1
    fi

    # The home page's JSON-LD description says what its meta description says.
    description=$(grep -oE '<meta name="description" content="[^"]*"' site/index.html | sed -E 's/.*content="//; s/"$//')
    grep -Fq "\"description\": \"$description\"" site/index.html || {
      echo "site/index.html: the JSON-LD description does not equal the meta description" >&2
      exit 1
    }

    # Favicons (issue #93): every declared `sizes` describes the file it names, and the home
    # page declares one larger than 48 px, which Google Search asks for. The files come
    # from `scripts/make-icon.swift --favicon site` (part of `make icon`).
    icon_sizes() {
      case "$1" in
        *.ico) python3 -c '
import struct, sys
data = open(sys.argv[1], "rb").read()
reserved, kind, count = struct.unpack("<HHH", data[:6])
assert reserved == 0 and kind == 1, "not an ICO file"
sizes = []
for i in range(count):
    w, h = data[6 + 16 * i], data[7 + 16 * i]
    sizes.append(f"{w or 256}x{h or 256}")
print(" ".join(sorted(sizes, key=lambda s: int(s.split("x")[0]))))' "$1" ;;
        *.png) python3 -c '
import struct, sys
data = open(sys.argv[1], "rb").read(24)
assert data[:8] == b"\x89PNG\r\n\x1a\n", "not a PNG file"
print("%dx%d" % struct.unpack(">II", data[16:24]))' "$1" ;;
        *) echo "unsupported" ;;
      esac
    }
    largest_icon=0
    while IFS= read -r link; do
      page=${link%%:*}; tag=${link#*:}
      href=$(sed -nE 's/.*href="([^"]*)".*/\1/p' <<< "$tag")
      declared=$(sed -nE 's/.*sizes="([^"]*)".*/\1/p' <<< "$tag")
      file="site/${href#/}"
      test -f "$file" || { echo "$page declares a missing icon: $href" >&2; exit 1; }
      actual=$(icon_sizes "$file")
      test "$declared" = "$actual" || {
        echo "$page: icon $href declares sizes=\"$declared\" but the file has $actual" >&2
        exit 1
      }
      if test "$page" = site/index.html; then
        for size in $actual; do
          test "${size%%x*}" -gt "$largest_icon" && largest_icon=${size%%x*}
        done
      fi
    done < <(grep -oE '<link rel="icon"[^>]*>' "${pages[@]}")
    test "$largest_icon" -gt 48 || {
      echo "site/index.html declares no favicon larger than 48 px" >&2
      exit 1
    }

    # The 404 page is part of the site, not a bare fallback: same header, same
    # footer, same design, and it links back to the one page that exists.
    for marker in 'class="site-header"' 'class="site-footer"' '/styles/main.css' 'href="/"'; do
        grep -Fq "$marker" site/404.html || {
            echo "site/404.html is missing required marker: $marker" >&2
            exit 1
        }
    done

    # site.mjs writes the footer into every page from site-source/site.json (#158), so the copies
    # stay identical byte for byte, stricter than the canonical check of its links.
    footer_of() { sed -n '/<footer class="site-footer">/,/<\/footer>/p' "$1"; }
    for page in "${pages[@]}"; do
      [ "$(footer_of site/index.html)" = "$(footer_of "$page")" ] || {
          echo "$page footer differs from site/index.html" >&2
          exit 1
      }
    done

    # Every screenshot is light for every visitor (#189): no dark capture is published,
    # and a name carries no appearance, so the canonical twin check asks for none.
    for shot in site/screenshots/*; do
      case "$(basename "$shot")" in
        *-light*|*-dark*) echo "screenshot named for an appearance: $shot; publish one light capture" >&2; exit 1 ;;
      esac
    done

    if grep -RinE 'codex-clipboard|annotation|red arrow|private repository' "${pages[@]}" site/styles site/scripts; then
      echo "website contains development-only or sensitive wording" >&2
      exit 1
    fi
)
if windowhop_site_checks; then
    pass "GitHub Pages site (WindowHop checks)"
else
    fail "GitHub Pages site failed the WindowHop checks"
fi

# --- text width (#171) -------------------------------------------------------------
# Text fills its column and the page reserves the scrollbar's space. scripts/croqui_check.py is
# Workbench's canonical copy (martonpaulo/workbench#2942): never edit it here. It needs Node 22
# and downloads its rules once; croqui.json holds this site's settings.
if python3 -B scripts/croqui_check.py site; then
    pass "no text width cap on the site, and the scrollbar's space is reserved"
else
    fail "a site page or stylesheet caps text width or lacks scrollbar-gutter: stable (#171)"
fi

# --- security.txt (#190) -------------------------------------------------------
# The committed file has no Expires; the deploy stamps one on its staged copy and must upload
# the dot folder, which actions/upload-pages-artifact leaves out by default.
security_dir=$(mktemp -d)
mkdir -p "$security_dir/.well-known"
cp site/.well-known/security.txt "$security_dir/.well-known/security.txt"
if python3 scripts/stamp-security-txt.py "$security_dir" \
    && grep -qE '^Expires: [0-9-]+T[0-9:]+Z$' "$security_dir/.well-known/security.txt" \
    && ! python3 scripts/stamp-security-txt.py "$security_dir" 2>/dev/null; then
    pass "security.txt has Contact, Policy and Canonical, and the deploy stamps Expires once"
else
    fail "site/.well-known/security.txt or scripts/stamp-security-txt.py is wrong (RFC 9116, #190)"
fi
rm -rf "$security_dir"
if grep -q 'stamp-security-txt.py "$RUNNER_TEMP/site"' .github/workflows/deploy.yml \
    && grep -q 'include-hidden-files: true' .github/workflows/deploy.yml; then
    pass "deploy.yml stamps security.txt and uploads /.well-known/"
else
    fail "deploy.yml must run stamp-security-txt.py and upload with include-hidden-files: true (#190)"
fi

# --- release notes pages (#128) ------------------------------------------------
# Sparkle's update window shows the site's notes page for each version, written at
# deploy time from CHANGELOG.md. The script must render the current changelog, and
# every appcast item with a changelog entry must link its page, not GitHub's.
notes_dir=$(mktemp -d)
cp -R site/. "$notes_dir"
if scripts/render-release-notes.sh --site "$notes_dir" --appcast appcast.xml 2>/dev/null \
    && cmp -s appcast.xml "$notes_dir/appcast.xml" \
    && [ -f "$notes_dir/release-notes/$CHANGELOG_VERSION/index.html" ] \
    && [ -f "$notes_dir/release-notes/$CHANGELOG_VERSION/update/index.html" ] \
    && [ -f "$notes_dir/release-notes/index.html" ]; then
    pass "release notes render from CHANGELOG ($CHANGELOG_VERSION included), with the feed beside them"
    if python3 scripts/release_notes_html_check.py "$notes_dir"; then
        pass "rendered release notes have well-nested inline tags and no stray backtick"
    else
        fail "a rendered release-notes page has mis-nested inline tags or a stray backtick (scripts/release_notes_html_check.py)"
    fi
    # Sparkle's window shows the update page alone, so its head carries the appearance choice, the font
    # and every stylesheet of the 404 that it comes from (#158).
    head_missing=$(for needed in 'localStorage.getItem("theme")' \
        /styles/look.css /styles/accent.css /styles/site.css /scripts/main.js; do
        grep -qF "$needed" "$notes_dir/release-notes/$CHANGELOG_VERSION/update/index.html" || printf '%s ' "$needed"
    done)
    if [ -z "$head_missing" ]; then
        pass "the update page's head carries the site's appearance choice, font and styles"
    else
        fail "the update page's head lacks: $head_missing"
    fi
else
    fail "scripts/render-release-notes.sh did not render the notes for $CHANGELOG_VERSION"
fi
rm -rf "$notes_dir"
if grep -q "releaseNotesLink>https://github.com/" appcast.xml; then
    fail "appcast.xml links a GitHub release page; link https://windowhop.martonpaulo.com/release-notes/X.Y.Z/"
else
    if grep -o '<sparkle:releaseNotesLink>[^<]*' appcast.xml \
        | grep -vqE 'windowhop\.martonpaulo\.com/release-notes/[0-9]+\.[0-9]+\.[0-9]+/update/$'; then
        fail "an appcast releaseNotesLink is not an update page /release-notes/X.Y.Z/update/"
    else
        pass "appcast release notes link the site's update pages"
    fi
fi
grep -qF 'render-release-notes.sh --site "$RUNNER_TEMP/site"' .github/workflows/deploy.yml \
    || fail "deploy.yml does not render the release notes"
# GitHub counts every request for a release file, a HEAD too, so a workflow that checks one by its
# address raises the download count the site shows (#216).
if grep -nE 'github\.com/(\$REPO|\$GITHUB_REPOSITORY|martonpaulo/windowhop)/releases/(latest/)?download/' .github/workflows/*.yml; then
    fail "a workflow requests a release file of its own by address; read the release's assets through gh api (#216)"
else
    pass "no workflow requests its own release files by address"
fi
# A job reads only the outputs of the jobs in its own `needs`; the deploy job once read scope's
# commit without listing it and its read-back received an empty SHA (#150).
if python3 - <<'PY'
import re, sys
text = open(".github/workflows/deploy.yml").read()
blocks = re.split(r"\n  (?=[a-z][\w-]*:\n)", text.split("\njobs:\n", 1)[1])
bad = []
for block in blocks:
    name = block.split(":", 1)[0]
    needs = re.search(r"^    needs: (.*)$", block, re.M)
    listed = set(re.findall(r"[\w-]+", needs.group(1))) if needs else set()
    for used in set(re.findall(r"needs\.([\w-]+)\.outputs", block)) - listed:
        bad.append(f"{name} reads {used} without needing it")
print("\n".join(bad))
sys.exit(1 if bad else 0)
PY
then
    pass "deploy.yml jobs list every job whose outputs they read"
else
    fail "deploy.yml has a job reading outputs of a job it does not need"
fi

# --- canonical release scripts ------------------------------------------------
# These are byte-identical copies of Workbench's bench-release assets, whose
# own suites own their behavior (the conventions check reports a drifted copy).
# Here each one must parse and answer --help (notarize.sh has no --help), so a
# broken copy is caught before a tag.
script_failures=$failures
for script in package-app.sh make-dmg.sh make-appcast.sh publish-release.sh notarize.sh \
    release-notes.sh render-release-notes.sh render-download-count.sh verify-release-identity.sh verify-dmg-branding.sh sign-update.sh make-keys.sh \
    bump-version.sh verify-minimum-macos.sh; do
    if ! bash -n "scripts/$script"; then
        fail "scripts/$script does not parse"
    elif [ "$script" != notarize.sh ] && ! "scripts/$script" --help >/dev/null 2>&1; then
        fail "scripts/$script --help fails"
    fi
done
if [ "$failures" -eq "$script_failures" ]; then
    pass "canonical release scripts parse and answer --help"
fi

# --- release-script fixtures -------------------------------------------------
# These run the real scripts in isolation, publish-release.sh against a fake
# `gh`: no network, no token, no signing material, no real release.
for fixture in scripts/tests/publish-release-tests.sh scripts/tests/release-notes-tests.sh \
    scripts/tests/site-text-tests.py \
    scripts/tests/verify-update-continuity-tests.sh \
    scripts/tests/verify-release-identity-tests.sh scripts/tests/cask-digest-tests.sh; do
    if output=$("$fixture" 2>&1); then
        pass "$(printf '%s' "$output" | tail -1)"
    else
        printf '%s\n' "$output"
        fail "$(basename "$fixture") reported failures"
    fi
done

# --- one Swift for CI and a cloud session (#191) --------------------------------
CI_IMAGE=$(sed -nE 's/^ +container: ([^ ]+)$/\1/p' .github/workflows/validate.yml)
if [ -n "$CI_IMAGE" ] && grep -qxF "IMAGE=\"$CI_IMAGE\"" scripts/cloud-swift.conf; then
    pass "cloud-swift.conf pins the Swift image of CI's kit job"
else
    fail "scripts/cloud-swift.conf and validate.yml name different Swift images"
fi

# --- secrets must never be committed -----------------------------------------
if git ls-files | grep -iE "private.?key|\.p12$|\.pem$"; then
    fail "potential secret file tracked in git"
else
    pass "no secret-looking files tracked"
fi

echo ""
# AGENTS.md stays within the 24,000-byte context budget; its long sections live in docs/patterns.md (#154).
AGENTS_BYTE_BUDGET=24000
agents_bytes=$(wc -c < AGENTS.md | tr -d ' ')
if [ "$agents_bytes" -gt "$AGENTS_BYTE_BUDGET" ]; then
    fail "AGENTS.md is $agents_bytes bytes, over $AGENTS_BYTE_BUDGET; move a section into docs/patterns.md"
else
    pass "AGENTS.md is $agents_bytes bytes"
fi

if [ "$failures" -gt 0 ]; then
    echo "validation FAILED with $failures problem(s)"
    exit 1
fi
echo "validation passed"
