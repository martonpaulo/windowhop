#!/bin/bash
# Executable fixtures for scripts/render-download-count.sh (#188): they run the real script
# on a staged copy of the committed page against a stub `gh`, so no network or token is
# involved. The hero line links the download count to the releases page and the star count
# to the repository's home page, and leaves out a count under its shown-from threshold.
set -euo pipefail
cd "$(dirname "$0")/../.."
REPO_ROOT=$PWD

. "$REPO_ROOT/scripts/tests/lib/check.sh"

SANDBOX=$(mktemp -d)
trap 'rm -rf "$SANDBOX"' EXIT
mkdir "$SANDBOX/bin"
# The stub answers the two calls the script makes: the releases' installer download
# counts (one per line) and the repository's star count.
cat > "$SANDBOX/bin/gh" <<'STUB'
#!/bin/bash
case "$*" in
  *"/releases"*) printf '%s\n' "$FAKE_DOWNLOADS" ;;
  *) printf '%s\n' "$FAKE_STARS" ;;
esac
STUB
chmod +x "$SANDBOX/bin/gh"

# hero_line DOWNLOADS STARS: the script's hero-stats element for those counts.
hero_line() {
    rm -rf "$SANDBOX/site"
    cp -R "$REPO_ROOT/site" "$SANDBOX/site"
    # The script exits 0 whatever it shows: a count must never block a deploy.
    PATH="$SANDBOX/bin:$PATH" WINDOWHOP_REPOSITORY=owner/app FAKE_DOWNLOADS="$1" FAKE_STARS="$2" \
        scripts/render-download-count.sh "$SANDBOX/site" > /dev/null || echo "exit $?"
    grep -o '<p class="hero-stats".*</p>' "$SANDBOX/site/index.html"
}

DOWNLOADS='<a target="_blank" href="https://github.com/owner/app/releases" rel="noopener">1,234 downloads</a>'
STARS='<a target="_blank" href="https://github.com/owner/app" rel="noopener">★ 28 stars</a>'
check "both counts are links: downloads to releases, stars to the home page" \
    "$(hero_line $'1000\n234' 28)" "<p class=\"hero-stats\" id=\"hero-stats\">$DOWNLOADS$STARS</p>"
check "a star count under 10 is left out" \
    "$(hero_line 1234 9)" "<p class=\"hero-stats\" id=\"hero-stats\">$DOWNLOADS</p>"
check "a download count under 100 is left out" \
    "$(hero_line 99 28)" "<p class=\"hero-stats\" id=\"hero-stats\">$STARS</p>"
check "with both under their thresholds the line stays hidden" \
    "$(hero_line 99 9)" '<p class="hero-stats" id="hero-stats" hidden></p>'

# The README's two pictures carry the same counts, and an empty picture stands for one left out.
hero_line $'1000\n234' 9 > /dev/null
check "the downloads picture holds the grouped count" \
    "$(grep -o '<title>.*</title>' "$SANDBOX/site/readme/downloads.svg")" "<title>1,234 downloads</title>"
check "a star count under 10 gives an empty picture" \
    "$(grep -c '<title>' "$SANDBOX/site/readme/stars.svg" || true)" "0"

finish "download-count"
