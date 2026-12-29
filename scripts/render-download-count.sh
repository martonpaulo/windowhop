#!/usr/bin/env bash
# Canonical download and star counts for the owner's product sites (#2960). Copy it unchanged to
# scripts/render-download-count.sh in each repository whose site-source/site.json shows the counts;
# bench-setup alignment reports a drifted copy.
#
# Writes GitHub's numbers into a staged copy of the site, for the deploy workflow:
#   index.html              "Downloaded N times" in the empty download-count element, and both numbers, each a
#                           link, in the empty hero-stats element, the two elements site.mjs writes hidden
#   stats.json              {"downloads": N, "stars": N}, a missing number left out
#   readme/downloads.svg    the same numbers as pictures for the README, which can run no script and load
#   readme/stars.svg        no font; each carries its own dark ground, so one file reads on both GitHub pages
#   readme/<count>-light.svg and readme/<count>-dark.svg
#                           the README header's round pictures (#3127), when readme_header.py wrote docs/readme/header/count.json
# So the numbers are plain text in the published HTML: no request at view time, and the same with JavaScript off.
#
# What it counts comes from product.downloadUrl in site-source/site.json,
# https://github.com/OWNER/NAME/releases/latest/download/<App>-<version>.dmg: every release's <App>-<version>.dmg
# and <App>-<version>-Installer.zip, the files a person downloads to install. <App>-<version>.zip, Sparkle's
# update archive, is not counted: an update is an existing install. --installers names another pattern: a repository
# with several tools names the installers of them all.
# The download number is one total for the repository (#3351): those files, plus the number of each store and package
# registry in count.json's `stores`, which store_counts.py beside this script reads (--days is its record of days),
# less --own-downloads, the fetches the repository's own workflows made. When one source fails there is no partial sum:
# the last published total stays.
# The pictures' colors come from theme.look in the same file: the ground is the light text color, the icon the
# first screen's button (white when that is the ground), the number white, the noun the dark page's muted text.
#
# With that count.json the colors, the letters and the address of the last deploy come from it, so a number that
# GitHub does not give now keeps the one in the published stats.json. The page's two elements and the record are then
# optional: with no record, the repository is $GITHUB_REPOSITORY and --installers names the files.
#
# Any other failure to get a number (no gh, no token, an API error, a total of zero) leaves that number out, and the
# script exits 0: a missing count never blocks a deploy. A page shows a count only from its threshold, as
# landing-pages.md says: stars from 10, downloads from 100. A README picture left out is an empty one, because
# the README links to it either way. Writes only into the staged copy, and refuses the tracked site/ itself.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib/cli.sh"
cd "$(dirname "$0")/.."

usage() {
  cat <<'USAGE'
usage: scripts/render-download-count.sh --site <staged-dir> [--record <site.json>] [--installers <regex>]
                                        [--days <days.json>] [--own-downloads <n>]
  --site <staged-dir>     a staged copy of site/ to write the counts into
  --record <site.json>    the product's record (default site-source/site.json)
  --installers <regex>    the release files to count, a jq regular expression (default: the record's
                          <App>-<version>.dmg and <App>-<version>-Installer.zip)
  --days <days.json>      the kept days of a store that shows a time window only (store_counts.py keep)
  --own-downloads <n>     downloads of these files that the repository's own workflows made, left out of the total
  --help                  show this help
USAGE
}

site_dir=''
record=site-source/site.json
installers=''
days=''
own=0
while [[ $# -gt 0 ]]; do
  case $1 in
    --site) need_value "$@"; site_dir=$2; shift 2 ;;
    --record) need_value "$@"; record=$2; shift 2 ;;
    --installers) need_value "$@"; installers=$2; shift 2 ;;
    --days) need_value "$@"; days=$2; shift 2 ;;
    --own-downloads) need_value "$@"; own=$2; shift 2 ;;
    --help) usage; exit 0 ;;
    *) fail_usage "unknown option $1" ;;
  esac
done
[[ -n $site_dir ]] || fail_usage '--site is required'
[[ $own =~ ^[0-9]+$ ]] || fail_usage '--own-downloads takes a whole number'
header=docs/readme/header/count.json
[[ -f $header ]] || header=''
[[ -n $header || -f $site_dir/index.html ]] || die "no index.html in $site_dir"
site_dir=$(cd "$site_dir" && pwd -P)
[[ ! $site_dir -ef site ]] || fail_usage 'write into a staged copy of site/, never site/ itself'
if [[ ! -f $record ]]; then
  [[ -n $header && -n ${GITHUB_REPOSITORY:-} ]] || die "$record not found; the repository, the file names and the colors come from it"
  [[ -n $installers ]] || fail_usage "no $record names an installer; pass --installers"
fi

GITHUB=https://github.com
# The pictures' colors when the record has no look: GitHub's own dark ground, white, and its gray on dark.
NEUTRAL_GROUND=#1f2328 WHITE=#ffffff NEUTRAL_SOFT=#d1d9e0
# One line each: the repository, the installers' pattern, and the pictures' four colors.
fields=$(python3 - "$record" "$GITHUB" "$NEUTRAL_GROUND" "$WHITE" "$NEUTRAL_SOFT" "${GITHUB_REPOSITORY:-}" <<'PY'
import json
import re
import sys

record, github, neutral_ground, white, neutral_soft, here = sys.argv[1:]
try:
    with open(record, encoding="utf-8") as handle:
        site = json.load(handle)
except FileNotFoundError:
    site = {"product": {"downloadUrl": "%s/%s/releases/" % (github, here)}}
url = site.get("product", {}).get("downloadUrl") or ""
found = re.fullmatch(re.escape(github) + r"/([\w.-]+/[\w.-]+)/releases/latest/download/(.+)-[0-9][0-9.]*\.dmg", url)
repository = found or re.match(re.escape(github) + r"/([\w.-]+/[\w.-]+)/releases/", url)
if not repository:
    sys.exit("error: %s: product.downloadUrl is not a GitHub release" % record)
print(repository.group(1))
# Bracketed, never a backslash, so the pattern needs no escaping in jq.
print("^%s-[0-9.]+(-Installer[.]zip|[.]dmg)$" % re.sub(r"([.+*?()\[\]{}^$|])", r"[\1]", found.group(2)) if found else "")
look = site.get("theme", {}).get("look", {}).get("palette", {})
light, dark = look.get("light", {}), look.get("dark", {})
first = {**light, **light.get("hero", {})}
ground, icon = light.get("text", neutral_ground), first.get("button", white)
colors = [ground, icon if icon.lower() != ground.lower() else white, white, dark.get("muted", neutral_soft)]
for color in colors:
    if not re.fullmatch(r"#[0-9a-fA-F]{3}(?:[0-9a-fA-F]{3})?", color):
        sys.exit("error: %s: %s is not a hex color" % (record, color))
    print(color)
PY
)
{ read -r repo; read -r pattern; read -r PICTURE_GROUND; read -r PICTURE_LIGHT; read -r PICTURE_INK; read -r PICTURE_SOFT; } <<<"$fields"
installers=${installers:-$pattern}
[[ -n $installers ]] || fail_usage "$record names no <App>-<version>.dmg; pass --installers"

page="$site_dir/index.html"
placeholder='<p class="download-count" id="download-count" hidden></p>'
stats_placeholder='<p class="hero-stats" id="hero-stats" hidden></p>'
repo_url="$GITHUB/$repo"
STARS_SHOWN_FROM=10
DOWNLOADS_SHOWN_FROM=100
SVG_NS="http://www.w3.org/2000/svg"
PICTURE_MIN_WIDTH=172
PUBLISHED_SECONDS=10
[[ -n $header ]] || grep -Fq -e "$placeholder" -e "$stats_placeholder" "$page" || die "$page has no empty download-count or hero-stats element to fill"

# A literal substring replace: awk's index() takes no pattern, and bash's own
# ${var/old/new} treats quotes in the replacement differently across versions.
replace() {
  [[ -f $page ]] || return 0
  awk -v old="$1" -v new="$2" '{
    i = index($0, old)
    if (i) $0 = substr($0, 1, i - 1) new substr($0, i + length(old))
    print
  }' "$page" > "$page.tmp" && mv "$page.tmp" "$page"
}

# 1234567 -> 1,234,567, independent of the runner's locale.
group() {
  local digits=$1 grouped=""
  while [ ${#digits} -gt 3 ]; do
    grouped=",${digits: -3}$grouped"
    digits=${digits:0:${#digits}-3}
  done
  echo "$digits$grouped"
}

# Prints the sum of the stores' own numbers, 0 with no counted store; fails when one gives none.
store_downloads() {
  [[ -n $header ]] && grep -q '"stores"' "$header" || { echo 0; return 0; }
  python3 scripts/store_counts.py total ${days:+--days "$days"}
}

# Prints the one download total, or nothing.
downloads() {
  local counts count stores total=0
  counts=$(gh api --paginate "repos/$repo/releases" \
    --jq ".[].assets[] | select(.name | test($(python3 -c 'import json, sys; print(json.dumps(sys.argv[1]))' "$installers"))) | .download_count") \
    || { echo "download count omitted: GitHub API request failed" >&2; return 0; }
  while IFS= read -r count; do
    [ -n "$count" ] || continue
    [[ "$count" =~ ^[0-9]+$ ]] || { echo "download count omitted: unexpected API value" >&2; return 0; }
    total=$((total + count))
  done <<< "$counts"
  stores=$(store_downloads) && [[ $stores =~ ^[0-9]+$ ]] || { echo "download count omitted: a store gave no number" >&2; return 0; }
  total=$((total > own ? total - own : 0))
  total=$((total + stores))
  [ "$total" -gt 0 ] || { echo "download count omitted: no downloads reported" >&2; return 0; }
  echo "$total"
}

# Prints the repository's star count, or nothing.
stars() {
  local count
  count=$(gh api "repos/$repo" --jq '.stargazers_count') \
    || { echo "star count omitted: GitHub API request failed" >&2; return 0; }
  [[ "$count" =~ ^[0-9]+$ ]] && [ "$count" -gt 0 ] \
    || { echo "star count omitted: no stars reported" >&2; return 0; }
  echo "$count"
}

total=''
star_count=''
if command -v gh >/dev/null 2>&1; then
  total=$(downloads)
  star_count=$(stars)
else
  echo "counts omitted: gh is not installed" >&2
fi

# Prints the last deploy's number for a count, or nothing.
published() {
  local address
  address=$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1], encoding="utf-8"))["published"])' "$header")
  curl -fsS --max-time "$PUBLISHED_SECONDS" "$address" 2>/dev/null | python3 -c '
import json, sys
try:
    number = json.load(sys.stdin).get(sys.argv[1])
except (ValueError, AttributeError):
    number = None
if type(number) is int and number > 0:
    print(number)' "$1"
}
if [[ -n $header ]]; then
  [[ -n $total ]] || total=$(published downloads) || true
  [[ -n $star_count ]] || star_count=$(published stars) || true
fi

parts=()
if [ -n "$total" ] && [ "$total" -lt "$DOWNLOADS_SHOWN_FROM" ]; then
  echo "download count $total not shown: under $DOWNLOADS_SHOWN_FROM" >&2
elif [ -n "$total" ]; then
  grouped=$(group "$total")
  if [ "$total" -eq 1 ]; then noun="time"; else noun="times"; fi
  replace "$placeholder" "<p class=\"download-count\" id=\"download-count\">Downloaded $grouped $noun</p>"
  if [ "$total" -eq 1 ]; then noun="download"; else noun="downloads"; fi
  parts+=("<a target=\"_blank\" href=\"$repo_url/releases\" rel=\"noopener\">$grouped $noun</a>")
  echo "download count: $grouped" >&2
fi
if [ -n "$star_count" ] && [ "$star_count" -lt "$STARS_SHOWN_FROM" ]; then
  echo "star count $star_count not shown: under $STARS_SHOWN_FROM" >&2
elif [ -n "$star_count" ]; then
  grouped=$(group "$star_count")
  if [ "$star_count" -eq 1 ]; then noun="star"; else noun="stars"; fi
  parts+=("<a target=\"_blank\" href=\"$repo_url\" rel=\"noopener\">★ $grouped $noun</a>")
  echo "star count: $grouped" >&2
fi
{
  printf '{'
  [ -n "$total" ] && printf '"downloads": %s' "$total"
  [ -n "$total" ] && [ -n "$star_count" ] && printf ', '
  [ -n "$star_count" ] && printf '"stars": %s' "$star_count"
  printf '}\n'
} > "$site_dir/stats.json"

#   picture FILE COUNT SHOWN_FROM NOUN ICON_PATH
picture() {
  local file="$site_dir/readme/$1" count=$2 from=$3 noun=$4 icon=$5 number
  if [ -z "$count" ] || [ "$count" -lt "$from" ]; then
    printf '<svg xmlns="%s" width="1" height="64"/>\n' "$SVG_NS" > "$file"
    return
  fi
  number=$(group "$count")
  local width=$((112 + ${#number} * 17))
  [ "$width" -ge "$PICTURE_MIN_WIDTH" ] || width=$PICTURE_MIN_WIDTH
  cat > "$file" <<SVG
<svg xmlns="$SVG_NS" width="$width" height="64" viewBox="0 0 $width 64" role="img" aria-label="$number $noun"><title>$number $noun</title>
<rect width="$width" height="64" rx="14" fill="$PICTURE_GROUND"/>
<path transform="translate(20 18) scale(1.17)" d="$icon" fill="none" stroke="$PICTURE_LIGHT" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>
<g font-family="system-ui, -apple-system, 'Segoe UI', Helvetica, Arial, sans-serif" fill="$PICTURE_INK"><text x="64" y="32" font-size="26" font-weight="800">$number</text><text x="64" y="50" font-size="14" font-weight="600" fill="$PICTURE_SOFT">$noun</text></g></svg>
SVG
}
#   round_pictures NOUN COUNT SHOWN_FROM ICON_PATH: one picture for each of GitHub's two pages; no count, an empty one
round_pictures() {
  python3 - "$header" "$site_dir/readme" "$SVG_NS" "$@" <<'PY'
import json
import math
import sys

header, folder, namespace, noun, count, shown_from, icon = sys.argv[1:]
with open(header, encoding="utf-8") as handle:
    style = json.load(handle)
size, scale = style["size"], style["size"]["size"] / style["units"]
height, box = size["height"], size["icon"]
for theme, tone in style["colors"].items():
    drawn = '<svg xmlns="%s" width="1" height="%d"/>\n' % (namespace, height)
    if count and int(count) >= int(shown_from):
        words, at, paths = "{:,} {}".format(int(count), noun), 0, []
        for char in words:
            advance, path = style["letters"][char]
            paths.append('<path transform="translate(%d 0)" d="%s"/>' % (at, path) if path else "")
            at += advance
        left = size["left"] + box + size["gap"]
        width = math.ceil(left + at * scale + size["right"])
        baseline = height / 2 + style["capital"] * scale / 2
        drawn = (
            '<svg xmlns="{ns}" width="{w}" height="{h}" viewBox="0 0 {w} {h}" role="img" aria-label="{words}"><title>{words}</title>\n'
            '<rect width="{w}" height="{h}" rx="{r:g}" fill="{fill}"/>\n'
            '<path transform="translate({x} {y:g}) scale({s:.4f})" d="{icon}" fill="none" stroke="{text}" stroke-width="{stroke}" '
            'stroke-linecap="round" stroke-linejoin="round"/>\n'
            '<g transform="translate({left} {base:.2f}) scale({k:.4f} -{k:.4f})" fill="{text}">{paths}</g></svg>\n'
        ).format(ns=namespace, w=width, h=height, words=words, r=height / 2, fill=tone["fill"], text=tone["text"], x=size["left"],
                 y=(height - box) / 2, s=box / 24, icon=icon, stroke=size["stroke"], left=left, base=baseline, k=scale, paths="".join(paths))
    with open("%s/%s-%s.svg" % (folder, noun, theme), "w", encoding="utf-8") as handle:
        handle.write(drawn)
PY
}
mkdir -p "$site_dir/readme"
DOWNLOADS_ICON='M12 3v12M7 10l5 5 5-5M4 20h16'
STARS_ICON='M12 2.6l2.9 5.9 6.5.9-4.7 4.6 1.1 6.5L12 17.4l-5.8 3.1 1.1-6.5-4.7-4.6 6.5-.9z'
if [[ -n $header ]]; then
  round_pictures downloads "$total" "$DOWNLOADS_SHOWN_FROM" "$DOWNLOADS_ICON"
  round_pictures stars "$star_count" "$STARS_SHOWN_FROM" "$STARS_ICON"
fi
picture downloads.svg "$total" "$DOWNLOADS_SHOWN_FROM" downloads "$DOWNLOADS_ICON"
picture stars.svg "$star_count" "$STARS_SHOWN_FROM" stars "$STARS_ICON"

if [ ${#parts[@]} -gt 0 ]; then
  joined=$(printf '%s' "${parts[@]}")
  replace "$stats_placeholder" "<p class=\"hero-stats\" id=\"hero-stats\">$joined</p>"
fi
