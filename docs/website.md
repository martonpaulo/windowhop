# WindowHop website deployment

The static product site is served from `site/` at <https://windowhop.martonpaulo.com/>.
It has no backend, package manager, analytics, or runtime dependency.

**Generated from the shared site library** ([#158](https://github.com/martonpaulo/windowhop/issues/158)).
`site-source/site.json` holds the content (the product, the navigation, the footer and every page as
the library's blocks) and the look (`theme.look`: the palette by role, the font and the corners).
`site-source/fragments/` holds the HTML the blocks do not cover: the game, the icon of its steps, the
help and the comparison. `product.json` holds the addresses and the privacy facts, from which the
privacy page, the 404 and the 410 are made. Workbench's `site.mjs` writes every page,
`styles/main.css`, `styles/look.css`, `styles/accent.css`, `scripts/main.js` and
`site/.site-library.json` (the library revision and each file's SHA-256):

```sh
node ~/proj/infra/workbench/skills/bench-setup/scripts/site.mjs build          # write site/
node ~/proj/infra/workbench/skills/bench-setup/scripts/site.mjs build --check  # name any drift
```

Never edit a generated file: `scripts/validate-site.sh` fails on any file that differs from its
recorded hash. WindowHop's own rules (the blue first screen and the game) and the [#170](https://github.com/martonpaulo/windowhop/issues/170) and [#178](https://github.com/martonpaulo/windowhop/issues/178) fixes the library lacks) live in `site/styles/site.css`, and the demo
in `site/scripts/demo.js`; both are hand-written. Every page has the library's System / Light /
Dark control in its header; the release-notes pages take the same head and header from the 404.

## Contents

- [Pages](#pages)
- [Texts for the next release](#texts-for-the-next-release)
- [Local preview](#local-preview)
- [Download link and download count](#download-link-and-download-count)
- [Release notes pages](#release-notes-pages)
- [GitHub Pages](#github-pages)

## Pages

Four indexed pages, each for its own searches, plus the 404 and the 410 ([#126](https://github.com/martonpaulo/windowhop/issues/126)):

| Page | File | Holds |
| --- | --- | --- |
| `/` | `site/index.html` | The game, the two paths to one window, the keys, the looks, install, good to know |
| `/help/` | `site/help/index.html` | Install steps, keys, Window Previews, troubleshooting, uninstall, FAQ |
| `/alttab-alternative/` | `site/alttab-alternative/index.html` | The AltTab comparison ([#94](https://github.com/martonpaulo/windowhop/issues/94)) |
| `/privacy/` | `site/privacy/index.html` | What the app and the site do with data, from `product.json` |

**The look** ([#204](https://github.com/martonpaulo/windowhop/issues/204)). A building at night has many windows, and the eye goes to the lit one.
Blue is the building. Yellow means the window the person wants, or a button that leads to it, and
nothing else; the app icon says the same. On a light ground a yellow button fails the contrast
rule, so buttons there are blue. The font is Gabarito (SIL OFL 1.1, its license beside it in
`site/assets/fonts/`).

Every page has its own `<title>`, meta description, canonical URL, `og:url`, Open Graph and
Twitter tags, and a `sitemap.xml` entry. Each inner page carries a visible breadcrumb above
its title ("WindowHop", then the page) and a matching `BreadcrumbList`; the home page and the
404 carry neither ([#134](https://github.com/martonpaulo/windowhop/issues/134), superseding the
[#126](https://github.com/martonpaulo/windowhop/issues/126) removal). The site carries no
`FAQPage` markup: Google shows FAQ rich results only for government and health sites. They
share one header whose labels are identical on every page (the 404 included), and they load
styles and scripts from root paths (`/styles/main.css`), so any page works at any depth.

**The game.** In the first screen the visitor looks for the window «Invoice 204» in two rounds
(`site/scripts/demo.js`). «Your Mac» lists eight running apps by icon, some with no window, and then
goes through the windows of one app. «WindowHop» lists the six windows by title. The result counts the
visitor's own presses. The light follows the window in front. The windows and both lists are in the
page's HTML, so nothing moves when the script starts, and without it the page still reads.

**Motion.** Sections with `.reveal` fade up once as they scroll into view
(`site/scripts/main.js`). The hidden start exists only when the inline head script set
`html.js` and motion is allowed, so nothing is hidden without JavaScript or with Reduce Motion.

**Text width.** Text fills its column, the page width: no rule gives a paragraph, a
heading or a list a width cap of its own (no `max-width` on text, no `ch` length), and `html`
reserves the scrollbar's space (`scrollbar-gutter: stable`), so short and long pages share one
left edge. `scripts/croqui_check.py`, Workbench's canonical copy run by `make validate` with the settings of
`croqui.json`, fails on either ([#171](https://github.com/martonpaulo/windowhop/issues/171)).

**Interaction rules** live in one place in the library's `site/styles/main.css` (section 2): anything
clickable shows the pointer and nothing else does; controls and drawings are not selectable,
running text is; only clickable elements move on hover, lifting by `--lift` with one shared
transition; every external link gets its arrow from one `a[href^="http"]::after` rule, never
from markup. `site.mjs` writes the same header and footer into each page, and
`make validate` fails when a copy drifts.

**Screenshots are light for every visitor.** A product shows best in light pictures
(workbench#2706), so `site/screenshots/` holds one light capture of each view, with no
appearance in its name, and every page shows it in both appearances; the page itself still
follows the visitor's appearance ([#189](https://github.com/martonpaulo/windowhop/issues/189)).
`make validate` fails on a file named `-light` or `-dark`.

## Texts for the next release

The site describes the release it offers, 3.0.0, which needs Apple silicon and has no search. The next
release changes both ([#212](https://github.com/martonpaulo/windowhop/issues/212),
[#208](https://github.com/martonpaulo/windowhop/issues/208)). `make validate` fails on the old texts as
soon as `Support/Info.plist` has another version. The version bump puts these in their place and then
deletes this section:

| Where | New text |
| --- | --- |
| `compare-body.html`, Search by typing | `<span class="yes">Yes, free</span>` |
| `compare-body.html`, Choose AltTab if | Delete «You want to search windows by typing today…»; «Your macOS version is older than macOS 26.» |
| `compare-body.html`, Macs | `<span class="yes">Intel and Apple silicon, macOS 26 or later</span>`; «You have a Mac with macOS 26 or later.» |
| `help-body.html`, keys | `<kbd>⌥</kbd>` and the letter on a tile, or a click: Switch to that window. New row: Part of a title or an app's name: Show only the windows that match |
| `help-body.html`, Which Macs | Any Mac with macOS 26 or later, with Apple silicon or an Intel processor. |
| `help-body.html`, Can I search windows by title? | Yes. While the switcher is open, type part of the window's title or of its app's name. Delete removes a letter, and Escape clears the text. |
| `site.json`, How is it different from AltTab? | WindowHop is based on AltTab and keeps fewer settings. AltTab has more options, and a paid Pro version. |
| `site.json`, home description | …for macOS 26. Free and open source. |
| `site.json`, what you need | You need a Mac with macOS 26 or later. |
| `site.json`, comparison summary | …AltTab reaches every window, with some styles and the search in a paid Pro version… |
| `README.md` | Requirements without the sentence on 3.0.0; «WindowHop does not arrange windows or open apps.» |

## Local preview

```sh
make validate
python3 -m http.server 8080 --directory site
```

Open <http://127.0.0.1:8080/> in both acceptance engine families, **Chromium and WebKit**
(Safari is a WebKit validation target). Verify desktop/mobile widths, keyboard focus, Light
and Dark Mode, and Reduce Motion in each.

Static validation has two parts, both run by `make validate`. `scripts/validate-site.sh` is
Workbench's canonical copy, kept byte-identical and run with `--generated release-notes/`. It
checks every page as one set: the `CNAME` host, the canonical URL, `og:url`, `noindex`,
`robots.txt` and `sitemap.xml`, title and description parity, unique titles, header and footer
links, external links, local references, breadcrumbs, and the deploy's asset-version step. The
"GitHub Pages site" section of `scripts/validate.sh` holds WindowHop's own site rules, described
below: required files, version and download sync with `Support/Info.plist`, markers, the home
page's JSON-LD description, no stylesheet rule whose selector runs into an at-rule
([#133](https://github.com/martonpaulo/windowhop/issues/133)), favicon sizes, 404 parity, the
footer byte for byte, and no screenshot named for an appearance ([#134](https://github.com/martonpaulo/windowhop/issues/134)).

`site/.well-known/security.txt` ([RFC 9116](https://www.rfc-editor.org/rfc/rfc9116)) holds
`Contact`, `Policy` and `Canonical`. A fixed `Expires` would go stale, so the deploy adds one,
180 days after the deploy, with `scripts/stamp-security-txt.py`, and uploads the dot folder with
`include-hidden-files: true` ([#190](https://github.com/martonpaulo/windowhop/issues/190)).

CI currently performs static site validation; it does not run either browser engine.
Use existing browser tooling for interaction and computed-style checks, and record the
browser/version and outcome for each engine. Visual appearance judgment remains human
verification. If an engine is unavailable, report that exact gap rather than treating a
Chromium pass as WebKit evidence. Adding an automated browser matrix or a browser dependency
requires a separate scoped change; do not install tooling merely to record this policy.

Controls (links styled as controls, buttons, FAQ summaries) take `--control-padding-y` (6px) of vertical
padding in `site/styles/site.css`, so each is at least 24px high (WCAG 2.2 target size). The browser
check is a computed-style pass over `a, button, summary` at 1280 and 390 px wide: none under 24px high
or under 6px of vertical padding; the brand link is exempt, as its 36px icon is its height
([#170](https://github.com/martonpaulo/windowhop/issues/170)).

Project, release, download, license, issue, and attribution URLs and the displayed version
live in the HTML of every page, so every link works without JavaScript; `site/scripts/main.js`
keeps the copyright year current over a static fallback and runs the scroll-in motion. `make validate` fails on any `href="#"` and whenever the download URL,
release-notes tag, or version text does not match `Support/Info.plist`. A version bump sets
`product.version` and `product.downloadUrl` in `site-source/site.json`, and the version in
the fragments that name it (`download.html`, `help-body.html`, `compare-body.html`), then rebuilds with `site.mjs build`.
`site/favicon.ico` (16, 32 and 48 px) and `site/favicon-192.png` are generated by
`scripts/make-icon.swift --favicon` (part of `make icon`), a small-size rendition of the app icon's
mark. The same step writes the page's copies of the app icon, `site/assets/app-icon.png`
(512 px) and `site/apple-touch-icon.png` (180 px on white), from the app icon's drawing. The
validator checks that each declared `sizes` matches its file.
Final user-facing images come from WindowHop's privacy-safe render harness; annotated
development references never belong in `site/`. `docs/` holds developer documentation
and is never published.

## Download link and download count

Every Download button, and the JSON-LD `downloadUrl`, is
`https://github.com/martonpaulo/windowhop/releases/latest/download/WindowHop-<version>.dmg`:
the signed disk image itself, with no unzip step. Releases also publish
`WindowHop-<version>-Installer.zip` (the same DMG wrapped so Finder keeps its custom file
icon) and `WindowHop-<version>.zip` (the Sparkle update archive); the site links neither.
`make validate` fails when any download link or `downloadUrl` names another file
or another version.

The download section shows "Downloaded N times", and the hero shows the same total and the
repository's GitHub star count in one quiet line of text under the buttons, «N downloads ·
★ M stars». Each count is its own link, opened in a new tab: the download count
to the releases page, `https://github.com/martonpaulo/windowhop/releases`, and the star count
to the repository's home page, `https://github.com/martonpaulo/windowhop`, where the Star
button is ([#188](https://github.com/martonpaulo/windowhop/issues/188)). The page shows a
count only from its threshold, the rule of Workbench's landing-page standard: stars from 10,
downloads from 100; a count below it is left out with its separator, and with both below,
the line stays hidden. The same step writes `/stats.json` (`{"downloads": N, "stars": N}`), and
the two pictures `/readme/downloads.svg` and `/readme/stars.svg` that the README shows. The README so
carries the site's count rather than GitHub's total, which also counts Sparkle update archives. The number is the sum of GitHub's
`download_count` over every release's `WindowHop-<version>.dmg` and
`WindowHop-<version>-Installer.zip`: the files a person downloads to install. Sparkle update
archives are excluded because an update is an existing install (`docs/product.md`), and so is
`checksums.txt`. The number is public release data; nothing is collected from visitors.

The committed page keeps both elements (`#download-count`, `#hero-stats`) empty and
`hidden`. At deploy time `scripts/render-download-count.sh`, Workbench's shared copy
([workbench#2960](https://github.com/martonpaulo/workbench/issues/2960)), reads the repository, the installer's name and the pictures' colors from
`site-source/site.json` and fills a staged copy of `site/`
(never `site/` itself) from the GitHub API, so the published HTML carries the numbers as
text: no request at view time, and it reads the same with JavaScript off. When the API fails,
or reports zero, the script leaves that number out (an element with no number stays hidden)
and exits 0, so the deploy still succeeds without a count. To see
it locally, copy `site/` to a temporary directory and run the script on the copy.

The count refreshes on every deploy and at least weekly: `deploy.yml` has a Monday
`schedule` that republishes the newest `main` commit Validate passed. GitHub disables
scheduled workflows in a public repository after 60 days without activity; re-enable it from
the Actions tab if the count stops moving.

## Release notes pages

`scripts/render-release-notes.sh`, Workbench's shared copy ([#134](https://github.com/martonpaulo/windowhop/issues/134)), turns every released `CHANGELOG.md`
entry into `/release-notes/X.Y.Z/` and all of them into `/release-notes/`: site pages with the site's
header, footer and head tags (read from `site/404.html`, their one source), a breadcrumb and `noindex`.
It reads the entries through `scripts/release-notes.sh --json`, the one parser of the changelog, and
writes them to `/release-notes/releases.json` too. Each version
also gets `/release-notes/X.Y.Z/update/`, the page Sparkle's update window shows: the same
version section (date, version, changes) in the site's style and nothing else, with no
header, footer or page title. WindowHop grows the window to that page's height, capped at
the screen (`WindowHopUpdates/UpdateAlertSizer.swift`). A one-line-per-change page and the full site
page were tried first ([#128](https://github.com/martonpaulo/windowhop/issues/128)). `sparkle:fullReleaseNotesLink` points
to `/release-notes/` (the Version History button). Like the download count, it runs on the deploy's staged copy, so no
generated page is committed. `appcast.xml` links these pages: `release.yml` passes the
canonical `make-appcast.sh` `--release-notes-url` and `--full-release-notes-url`, with the
host read from `site/CNAME`, so no step edits the feed after it is written
([#134](https://github.com/martonpaulo/windowhop/issues/134)). It then dispatches Deploy once
the release is published, so the page exists when clients see the item. `make validate` renders the notes and fails on an appcast link to GitHub.
Code spans follow CommonMark (a run of backticks closes only on a run of the same length),
and a span that holds only a key or a key chord (`⌘⇧Tab`) renders as one keycap per key,
as the other pages show keys; the renderer's own suite in Workbench covers both, and
`scripts/release_notes_html_check.py` checks the rendered pages ([#171](https://github.com/martonpaulo/windowhop/issues/171)).

The same run serves the update feed at `/appcast.xml` ([#190](https://github.com/martonpaulo/windowhop/issues/190)): a copy of `appcast.xml` at the newest
commit of `main`, whichever commit the site itself comes from. The release commits the feed's entry
without a Validate run, so a feed from the last validated commit would lose the newest version.

## GitHub Pages

`.github/workflows/deploy.yml` waits for Validate to pass on `main`, copies `site/` to a
staging directory, writes the download count into that copy, uploads it, then deploys that
commit with GitHub's official Pages actions. The repository Pages
source must be **GitHub Actions**. The workflow uses only read access to repository content
plus the scoped `pages: write` and `id-token: write` permissions required for deployment.

Its `scope` job (`deployments: read`) skips the upload and deployment when `site/`,
`deploy.yml`, `appcast.xml`, `CHANGELOG.md` (the release notes pages) and the scripts that write
into the copy are identical to the commit of the last **successful** `github-pages`
deployment, so a documentation-only push publishes nothing. It compares against that
deployment rather than the previous push, so a site change whose deploy failed or was
cancelled still publishes next time. A manual `workflow_dispatch` always publishes (the
recovery path), the weekly `schedule` always publishes (its point is a fresh count; it needs
`actions: read` to find the last validated commit), and any doubt — API error, no successful deployment, unfetchable commit —
publishes too. The job log prints the compared SHAs and the changed paths.

No generated website files require manual editing after deployment. The release checklist
must confirm the public pages, that Download starts `WindowHop-<version>.dmg`, release notes,
source, issue, license, and AltTab comparison links before tagging a release.
