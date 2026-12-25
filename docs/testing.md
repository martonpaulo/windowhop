# Testing WindowHop

## Contents

- [Automated suite](#automated-suite)
- [Release and identity validators](#release-and-identity-validators)
- [Debug and visual harness](#debug-and-visual-harness)
- [Known pitfalls](#known-pitfalls)
- [Sparkle end-to-end](#sparkle-end-to-end)
- [Published screenshots](#published-screenshots)
- [Release publication order](#release-publication-order)
- [Manual release checklist](#manual-release-checklist)
- [Historical integration evidence](#historical-integration-evidence)

## Automated suite

```sh
swift build && swift test   # every unit and integration test, zero warnings
make test-kit               # the tests that need no Mac, on macOS or Linux (CI's kit job)
make test-mac               # the tests that need one (CI's build-and-test job)
make validate               # repository and documentation invariants
make strings-check          # the String Catalog matches the sources (CI build job)
make lint                   # SwiftLint and swift-format lint, warnings as errors (CI kit job)
```

The suite covers both held and sticky session state machines; tab grouping; Settings
window lifecycle; title fallback; MRU; keyboard shortcuts; persistence and migration;
the shared inclusion policy for minimized, hidden-app, PiP, other-Space, and
other-display windows; centralized defaults/reset coverage; and complete event-tap
sequence ownership.

Every test uses [Swift Testing](https://developer.apple.com/documentation/testing)
(`import Testing`, `@Test`, `#expect`, `#require`); there is no XCTest. Run one suite
or one test by its identifier:

```sh
swift test list                                 # every test identifier
swift test --filter SwitcherStateTests          # one suite
swift test --filter PreferencesTests/defaultValues   # one test
```

Swift Testing runs suites in parallel, where XCTest ran one test at a time:

- A suite that drives AppKit or other process-wide state (windows and key status,
  `UserDefaults.standard`, the default notification center, the main run loop) is nested
  in `SharedAppState`, which each test target declares, which is
  `.serialized`: its suites run one test at a time, setup to teardown.
- `ShortcutFormatter.keyLabels` is process-wide. A test that installs a layout runs on
  the main actor and restores the ANSI table before it returns, and every suite that
  reads printable-key labels runs on the main actor, so no test sees another's layout.
- `WindowHopKitTests` runs on Linux in CI and no Mac job repeats it, so it holds no test that Linux
  skips. A Kit rule whose test needs macOS (a real system value, Foundation behavior Linux lacks)
  is tested in `WindowHopCoreTests` ([#191](https://github.com/martonpaulo/windowhop/issues/191)).
- Setup is the suite's `init`; teardown is the `deinit` of a `final class` suite.
- A test that needs its own `UserDefaults` suite makes it with `TestDefaults`
  (`Tests/WindowHopTestSupport/`, shared by every test target) and calls `remove()` in
  teardown; `IsolatedPreferences` wraps it. The suite name is an absolute path under
  `$TMPDIR/windowhop-tests/`. A suite named without a path leaks
  `~/Library/Preferences/<name>.plist`, and no teardown can prevent it: cfprefsd writes
  the emptied domain back after the test process exits, even when the file was deleted
  ([#129](https://github.com/martonpaulo/windowhop/issues/129)). `scripts/validate.sh` rejects any other `UserDefaults(suiteName:)` in `Tests/`,
  and `make test` (through `scripts/check-test-defaults-leak.sh`) fails when a run leaves
  new `windowhop-tests-*.plist` files in `~/Library/Preferences`.
- A test that needs a display uses the `.needsDisplay` trait; Reduce Motion skips are
  `.disabled(if:)` traits; a condition known only inside the test calls `Test.cancel`.

AX observer lifecycle changes also run under the Thread Sanitizer:

```sh
swift test --sanitize=thread   # must report no "WARNING: ThreadSanitizer"
```

`TrackedAppLifecycleTests` overlaps start/stop requests on real observers (it observes
Finder and skips without it); `ObserverLifecycleTests` pins the generation rules.

A SwiftUI view's accessibility tree is read in-process, with no window, as
`AppearanceModePickerAccessibilityTests` does ([#182](https://github.com/martonpaulo/windowhop/issues/182)): SwiftUI builds the
nodes only after `NSApplication.finishLaunching()` (activation policy `.prohibited`) and
one Accessibility API question to the test's own process, and its `AccessibilityNode`s do
not cast to `NSAccessibilityProtocol`, so they are asked through `AnyObject`. The question
needs Accessibility trust, so the suite is skipped on a hosted runner.

Preview regressions pin:

- authorized, denied, restricted, not-determined, and revoked-during-use permission
  classification;
- loading, permission-blocked, unavailable, cached, and loaded skeleton/image states over one fixed
  canvas;
- stale asynchronous results to the stable window id and current session generation;
- window↔snapshot matching: Chromium-style decorated titles, same-app windows sharing
  one frame, invisible helper windows, and indistinguishable windows that must stay
  without a preview instead of receiving a guess;
- one shared Settings pane size, so neither selecting a pane nor a change inside one resizes or
  moves the window, and a shorter size for every pane alike on a small display;
- the Settings window position restored across launches with the one pane size kept, and a
  saved frame on a vanished display recovered onto the main display;
- borderless App Icons selection and the shared semantic preview selection plate in
  Light and Dark Mode;
- intentional semantic letterbox surfaces for wide and tall sources;
- the bottom-right app badge and exact `closeButton.center == canvas.origin` geometry;
- clip-safe 44 pt overlay hit areas, consistent row/column spacing, compact hidden metadata,
  and contextual overlay-only Settings geometry;
- expanded-preview target replacement, rapid navigation, same-app identities, closed
  targets, and cancellation invalidation without origin/activation state.

## Release and identity validators

```sh
scripts/verify-release-identity.sh --app build/WindowHop.app
scripts/verify-update-continuity.sh <previous.app> <candidate.app>
scripts/verify-dmg-branding.sh --dmg artifacts/WindowHop-1.3.1.dmg
scripts/verify-minimum-macos.sh --app build/WindowHop.app
```

`verify-minimum-macos.sh` fails when the main binary, an embedded framework or helper, or an
`LSMinimumSystemVersion` needs more than macOS 26.0 ([#201](https://github.com/martonpaulo/windowhop/issues/201)), or when a binary lacks a
processor, `arm64` or `x86_64` ([#212](https://github.com/martonpaulo/windowhop/issues/212)). `--launch` also starts the app and requires it to stay up; it
works only in CI, where `validate.yml` runs it on macOS 26 with each processor and `release.yml` on
the signed app. Workbench owns the script and tests its rules.

`make live-switch` then presses the real keys in that packaged app, on each processor: ⌘Tab with
the live previews, a switch to another window, a search with no match and with one, and a close through its question. It opens windows
and takes the keyboard, so it refuses to run outside CI, where GitHub's macOS runners give the
shell Accessibility and Screen Recording. A failure keeps its screenshots as an artifact of the run.
The close is proved on Apple silicon only: on GitHub's Intel runner macOS's own icon service aborts at
each start, `NSAlert` waits for it, and the test says «not checked» when it reads exactly that in the app.
For the same reason the Intel job skips `WindowHopCoreTests` and `WindowHopUITests`, which passed on a
real Intel Mac.

`verify-release-identity.sh` fails unless the app has:

- bundle id `com.martonpaulo.windowhop` and Team ID `TBN79KU9ML`;
- the reviewed stable Developer ID Application leaf certificate
  (`Support/ReleaseCertificate.cer`);
- the exact expected designated requirement;
- hardened runtime and the expected entitlement set;
- a valid deep signature and no nested executable signed by another team. A nested file
  counts as executable when any execute bit is set, owner-only included;
  `scripts/tests/verify-release-identity-tests.sh` (run by `make validate`) covers it with a
  fake `codesign` ([#167](https://github.com/martonpaulo/windowhop/issues/167)).

`verify-update-continuity.sh` applies the same contract to both releases and compares
their effective designated requirements, identifiers, teams, and entitlements.
`scripts/tests/verify-update-continuity-tests.sh` (run by `make validate`) covers it with a
fake `codesign`. The release workflow runs it against the latest published release's disk
image before notarization.

After a certificate renewal the previous release was signed by the previous leaf, so its
fixtures move to `Support/ReleaseIdentity/<last version>/` and the check takes
`--previous-expect Support/ReleaseIdentity/<last version>`; the workflow picks that directory
when it exists. 2.4.0 is the last release signed by the leaf the G2 renewal replaced
([#160](https://github.com/martonpaulo/windowhop/issues/160)).

The first release after the identifier move ([#43](https://github.com/martonpaulo/windowhop/issues/43)) is the one exception. Its previous
release is signed with the old identifier, so the plain comparison fails by design. For
that release only, run:

```sh
scripts/verify-update-continuity.sh --identifier-transition <old> com.martonpaulo.windowhop \
    <previous.app> <candidate.app>
```

`<old>` is `LegacyDomainMigration.legacyDomainName`. The previous app must pass the full
release-identity contract under `<old>`, the candidate under the new identifier, and the
two designated requirements may differ only in the `identifier "…"` clause. The mode does
not keep the TCC grant: users grant Accessibility (and Screen Recording, in Window
Previews mode) again after that update. Before that release, also prove with the Sparkle
end-to-end fixture below that an old-identifier build installs the new-identifier update.
`verify-dmg-branding.sh` validates the image, Finder resource icon, mounted volume icon,
background, `.DS_Store`, app, and Applications alias. The official workflow then waits
for notarization, staples and validates app and DMG tickets, and runs Gatekeeper before
creating a release.

## Debug and visual harness

```sh
.build.noindex/debug/WindowHop --dump-windows [--wait <seconds>]
.build.noindex/debug/WindowHop --dump-permissions
.build.noindex/debug/WindowHop --dump-previews
.build.noindex/debug/WindowHop --demo-switcher [--dark] [--many]
.build.noindex/debug/WindowHop --demo-settings [pane]
.build.noindex/debug/WindowHop --render-ui <directory>
.build.noindex/debug/WindowHop --probe-activation <pid> "<window title>" [--stop]   # on the real screen, with a disposable app only
.build.noindex/debug/WindowHop
log stream --level debug --process WindowHop   # in a second terminal
```

`--dump-previews` prints the real switcher-entry → window-server-window pairing the next
session would capture from, without requesting, keeping, or writing any image. It is the
fastest check for "this window shows another window's preview": stack several windows of
one browser at the same size and confirm every line resolves to its own title.

The harness keeps its settings in a domain of its own under `$TMPDIR`, also from a packaged build: it
never reads or writes yours ([#205](https://github.com/martonpaulo/windowhop/issues/205)).

`--render-ui` produces synthetic, privacy-safe PNGs for:

- App Icons, Window Previews and List in Light and Dark Mode, List also with long titles,
  the smallest and largest padding, and 120 scrolled rows ([#147](https://github.com/martonpaulo/windowhop/issues/147));
- a search in each style: matches, no match, and one listed window, for which the panel is widened ([#208](https://github.com/martonpaulo/windowhop/issues/208));
- loaded, letterboxed, loading, unavailable, and permission-blocked previews;
- expanded preview in both appearances;
- multi-row overflow;
- every Settings pane at the window's one size, Appearance also scrolled to its end, and Diagnostics also with no app and with 30 apps
  ([#157](https://github.com/martonpaulo/windowhop/issues/157)).

`Sources/WindowHop/OffscreenPictures.swift`, Workbench's shared copy
([workbench#2960](https://github.com/martonpaulo/workbench/issues/2960)), draws the pictures and gives the run settings of its own, so
`--render-ui` never reads or changes the installed app's, from a packaged build either. It fails when a
picture is empty, or has no name in `DebugHarness+Pictures.swift`. No Settings picture is published.

Development comparison captures should retain the previous design plus the selected
borderless/near-borderless, separator, and focus-plate candidates under `artifacts/`.
Only the selected coherent implementation belongs in runtime code and published images.

### Diagnosing a missing window

Use this procedure when a window is on screen but the switcher does not list it ([#156](https://github.com/martonpaulo/windowhop/issues/156)).
The commands print window titles only in your terminal, and the unified log marks titles
private. Never paste titles, URLs, document names or screenshots of personal windows into
a public issue: report app names, counts, phases and timings instead.

Start with **Settings › Diagnostics** ([#157](https://github.com/martonpaulo/windowhop/issues/157)): it lists every tracked app with its observer
state (Observing, Starting, Gave up, Refused, Not observed) and, per app, the windows shown,
not actual and kept out by each display rule. **Rescan** gives every observer that gave up
or was refused one more attempt. **Copy Report** copies the same facts, with no window
title, to paste into an issue. When the pane does not explain the missing window, continue:

1. Compare the running app with a fresh engine:

   ```sh
   .build.noindex/debug/WindowHop --dump-windows
   ```

   If the fresh dump lists the window and the running app does not, the running app lost
   state: continue with step 2. If neither lists it, public AX does not report it as a
   window. Check what the app reports, then `WindowEligibility`:

   ```sh
   osascript -e 'tell application "System Events" to tell process "<App>" to get {subrole, size} of every window'
   ```

2. Read the running app's counts while you press ⌘Tab (`pgrep -x WindowHop` gives its pid):

   ```sh
   log stream --level debug --style compact --predicate 'processID == <pid> AND subsystem == "com.martonpaulo.windowhop"'
   ```

   `snapshot: tracked N, eligible M, notActual K, excluded [...]` names every display rule
   that hid a window, and `notActual` the tracked windows judged not an actual window. A
   window that is not tracked is not counted there. The Diagnostics pane counts the same
   way, except WindowHop's own Settings window, which the trace counts while it is open.

3. Name the entries of the open switcher without a screenshot. The tiles expose their
   titles to accessibility; the script opens a session, reads them and closes it with
   Escape:

   ```sh
   osascript \
     -e 'tell application "System Events"' \
     -e 'key down command' -e 'key code 48' -e 'delay 0.8' \
     -e 'set found to {}' \
     -e 'set parts to entire contents of first window of (first process whose unix id is <pid>)' \
     -e 'repeat with e in parts' \
     -e 'try' -e 'if class of e is static text and value of e is not "" then set end of found to value of e' -e 'end try' \
     -e 'end repeat' \
     -e 'key code 53' -e 'key up command' -e 'return found' -e 'end tell'
   ```

4. Read what WindowHop stored in the last two days. macOS keeps only these rare events, at
   `notice` level: an app's observer gave up or recovered, the activation fall-back ran, macOS
   disabled the event tap and WindowHop turned it on again, and the session became unavailable
   or usable again with the number of windows removed ([#200](https://github.com/martonpaulo/windowhop/issues/200)). They hold process numbers and
   counts, never a title or an app name. Use the full path, because `log` alone is a zsh builtin:

   ```sh
   /usr/bin/log show --last 48h --style compact --predicate 'subsystem == "com.martonpaulo.windowhop"'
   ```

   `Log.StoredEvent` (`Sources/WindowHopSupport/Log.swift`) is the only place that stores a
   message. A new one must be rare and hold numbers only.

5. Follow an observer step by step. With the stream from step 2 running, activate
   the app or open a new window of it. A healthy observer logs `windows` lines for it. Each
   lifecycle step is a line `observer pid=<app pid> <event> -> <phase>`: `-> idle` after a
   series of `subscriptionFailed` means WindowHop stopped listening to that app, and the
   next session or activation logs `revive -> subscribing`. These lines are not
   stored: after a failure at login, step 4 shows only that the observer gave up.

6. Reproduce an app that does not answer Accessibility while WindowHop starts. Calculator
   holds no data, so freezing it is safe:

   ```sh
   open -a Calculator; sleep 3; kill -STOP "$(pgrep -x Calculator)"
   .build.noindex/debug/WindowHop --dump-windows --wait 66 &
   sleep 50; kill -CONT "$(pgrep -x Calculator)"
   sleep 3; osascript -e 'tell application "Calculator" to activate'
   wait
   ```

   About 30 `subscriptionFailed` lines end in `-> idle` after about 45 s, because each
   attempt waits for the 1 s AX messaging timeout. The activation then revives the
   observer and the dump lists Calculator. Wait a few seconds after `SIGCONT` before the
   activation: a frozen app cannot become active, and an activation that never happens
   proves nothing. A real browser is a poor substitute: launched by hand, it usually
   answers within a second, so freezing it after launch misses the window.

## Known pitfalls

Each of these cost a debugging session once.

- **Permissions come from the terminal app.** A process started in a terminal uses the Accessibility and Screen
  Recording grants of that terminal. Engine tests, `--dump-previews` and `screencapture` therefore work from a
  shell once the terminal has both.
- **A bare debug build reads the `WindowHop` settings domain**, not the domain of the installed app. When it
  ignores every shortcut, run `defaults read WindowHop switcherEnabled`.
- **Test the live keyboard with one WindowHop at a time.** Ask the owner of the Mac first. Quit the installed app,
  run `.build.noindex/debug/WindowHop`, post the keys with a `CGEvent` helper at `.cghidEventTap` and read the log.
  Then stop that process by its own number and open the installed app again.
- **A downloaded disk image always fails the first check of `verify-dmg-branding.sh`.** The Finder custom-icon flag is
  a local file attribute, and a download loses it. Mount the image and check the volume icon, the layout, the
  background, the Applications link and the signature by hand.
- **`secrets` in the `if:` of a workflow step breaks the whole file**: every push then fails after 0 seconds.
  Set an `env` flag on the job and test the flag.
- **The `awk` of macOS refuses a newline in a `-v` value.** Pass such a text through a file or standard input.
- **Brave can ignore the AppleScript `quit` command.** `kill -TERM` closes it, but its tabs may not come back.
  Save the address of every tab first.
- **A site check needs a browser that allows it.** A browser built into an agent's app can refuse to write to the
  clipboard and can have Reduce Motion on, so the demo starts paused. Safari refuses `http://127.0.0.1` when its
  HTTPS-only setting is on.

## Sparkle end-to-end

`--updater-e2e <feed-url>` drives a real `SPUUpdater` with an auto-accepting user driver.
The established local fixture validates three paths:

1. an older build downloads, EdDSA-verifies, replaces in place, and relaunches a newer
   build;
2. the newer build reports no update against the same feed;
3. a corrupted `sparkle:edSignature` is rejected and leaves the installed app unchanged.

For release-candidate continuity, build two Developer ID-signed bundles, validate both
with `verify-update-continuity.sh`, sign the candidate ZIP with
`scripts/sign-update.sh --archive <zip>`, which runs the resolved package's `sign_update`
(the same release as the embedded framework; never a separately downloaded copy), serve a local appcast, and run the old
bundle's `--updater-e2e` binary. Never put an ad-hoc or development-signed app in the
update feed. Sparkle keeps its own keys (`SU…`) in the bundle's settings domain, so with the app's
real bundle identifier this run changes them for the installed app too.

## Published screenshots

`scripts/capture-screenshots.sh` produces everything under `site/screenshots/`. It is a
driver over `scripts/lib/capture.sh`, Workbench's canonical capture protocol, kept
byte-identical. It launches `--demo-switcher`, which prints the handshake
`SCALE <backing scale>`, `WINDOW_ID <n>`, `APPEARANCE <light or dark>` and then `READY` once the window has settled; the library
refuses a scale below 2 or a dark window, captures that one window with `screencapture -l<n>`, stops the demo and writes
lossless WebP. The driver then caps the published width and writes the srcset variants.

Capturing an on-screen window is what makes those images look like macOS: `screencapture`
records the window as the compositor draws it, so the PNG keeps the rounded corners, the
real glass material, the window's own drop shadow, and transparent elevation around it, at
the display's backing scale. The offscreen `--render-ui` harness cannot: it rasterizes the
view tree into a flat bitmap with square corners, no shadow, and the non-glass fallback
background. `--render-ui` remains the layout and regression harness; it is not a source of
published images.

Requirements and constraints:

- **The capture is 2x on any Mac.** A capture inherits the backing scale of the display the
  window is on, so a 1x screen would halve every published image. When every display is
  1x, the script builds and starts `scripts/lib/capture-display.m`: a temporary HiDPI virtual
  display, extended to the right of the main display with `kCGConfigureForAppOnly`, so the
  arrangement reverts and the display disappears when the script exits. The demos move their
  window to the display with the highest backing scale before they announce `SCALE`, so the
  window server composites them at 2x with their real material and shadow. The tool uses the
  private `CGVirtualDisplay` class, a recorded exception limited to capture tooling
  ([patterns.md](patterns.md#hard-rules) › Public Apple APIs only, [#116](https://github.com/martonpaulo/windowhop/issues/116)); it needs clang from the command line tools.
- Screen Recording permission for the process running the script.
- `-l<windowid>` captures exactly the demo's own window, so no personal window can appear;
  `-o` is deliberately not passed, because it would drop the shadow.
- `--columns` pins the switcher grid, so wrapping does not follow whatever display the
  operator happens to use.
- Every published image is light, and the site shows it to every visitor
  ([#189](https://github.com/martonpaulo/windowhop/issues/189)).
- `width` and `height` of each picture in `site-source/site.json` are the file's pixels. Update them
  whenever the captures change size, then rebuild the site, or the page reserves the wrong box.
- Each capture declares a **maximum published width**, or `native`. A capture is taken at
  the display's backing scale, which is only the right size if the image is shown at half
  those pixels somewhere. The switcher panel is 1206 pt wide, so its capture is 2412 px,
  while the home page shows it at most 620 pt wide and opens the file itself on a click. The
  cap keeps it sharp in both and stops visitors paying for pixels nobody displays. Resampling uses `sips`, which is built into macOS and indistinguishable
  here from ImageMagick's Lanczos.
- Screenshots are published as **lossless WebP**, converted by the script with
  `cwebp -lossless`. The pixels are identical to the PNG, the alpha the shadow depends on
  survives, and the set drops from about 2.9 MB to 1.2 MB. Every browser on the supported
  macOS versions reads WebP, and no PNG fallback is kept: a second copy would only be an unreferenced file the repository
  validator rejects.
- The Window Previews picture is also published in narrower widths, `switcher-previews-<width>.webp`
  (480, 720, 958, 1200), which the site's `srcset` lists next to the full-size file so a phone does not download 1916 px to draw about 350. The script resamples
  them from the lossless capture and encodes them `-near_lossless 60`: plain lossless makes a
  resampled screenshot so much larger that a narrower width can outweigh the full one.
  `make validate` checks that every `srcset` candidate exists.

## Release publication order

The updater feed may only ever advertise files that already exist, so
publication is strictly ordered:

1. `scripts/publish-release.sh --tag <tag> --notes-file <notes> --artifact <file>…` stages
   every artifact in a **draft** release, verifies the complete set against the local files
   by name, byte count and SHA-256 digest (GitHub's stored `digest`), publishes, and verifies
   the draft state and the assets once more against the now-public release.
2. Only then does `scripts/make-appcast.sh` add the entry and push it to `main`.

Both steps are idempotent under retry, and neither is idempotent by assumption:

- A complete, matching public release is a read-only no-op. An **incomplete** one — a
  missing asset, one whose size differs, or a same-size asset with other bytes — fails and
  is left to an operator. An asset GitHub reports no digest for cannot be verified and also
  fails. A public asset is never overwritten.
- An incomplete **draft** is completed rather than recreated.
- A `gh` failure that is not "release not found" (auth, network) is fatal, never read as
  "no release yet".
- An unreadable draft state is fatal, never read as public, both before any write and
  after publishing; a release still a draft after publishing also fails. Either way the
  appcast step never runs.
- An existing appcast entry for the version is a no-op only when its build number,
  enclosure URL, signature and length all match. Any mismatch fails and prints the
  conflicting entry.

Because the feed is written last, every failure before it leaves `main` unmoved, so the
workflow's `tag commit == current origin/main` gate still holds for a normal rerun.

The release scripts are byte-identical copies of Workbench's `bench-release` assets, and
Workbench's own suites own their behavior. `scripts/validate.sh` checks that each copy parses
and answers `--help`; `check_repository_conventions.py` reports a drifted copy.
Workbench's `readme_header.py check --root .` fails when the README's header or a file of
`docs/readme/header/` differs from `product.json`. It runs on the maintainer's computer, by itself and in
`check_repository_conventions.py`, and not on CI, which has no copy of that script.
`scripts/tests/publish-release-tests.sh`, which `scripts/validate.sh` also runs, pins the
publication counterexamples WindowHop's audit found against the real script and a fake
`gh` — no network, no token, no signing material, no real release.
`scripts/tests/cask-digest-tests.sh` runs the checksum lines of `release.yml`'s Homebrew cask
step against a stub `gh`: the cask takes the published asset's 64-digit hex digest, and an
empty digest or a failed call's error body stops the step ([#159](https://github.com/martonpaulo/windowhop/issues/159)).

### Release rehearsal

A rehearsal of every local step, signed with the Keychain's Developer ID certificate, with no
publication:

```sh
scripts/package-app.sh --force                     # finds the Developer ID certificate
scripts/make-dmg.sh --force
scripts/verify-dmg-branding.sh --dmg artifacts/WindowHop-<version>.dmg
scripts/sign-update.sh --archive artifacts/WindowHop-<version>.zip   # login-Keychain key
```

Then run `scripts/make-appcast.sh --version … --build-number … --archive … --signature …`
in a scratch copy of the repository and check that `appcast.xml` gained one well-formed
entry. Signed, notarized publication is proven only by a real tag.

## Manual release checklist

Run from a clean copy under Applications with real Accessibility and, where applicable,
Screen Recording permission.

### Navigation

- [ ] ⌘Tab opens immediately, cycles and wraps; holding Tab stops at the last window; Shift reverses; arrow navigation follows
      rows; modifier release confirms the selected real window.
- [ ] Escape or outside click closes WindowHop and leaves focus, stacking, Space, and MRU
      unchanged.
- [ ] Return, Space, and tile click activate exactly the selected real window.
- [ ] Typing keeps the matching windows with the best one selected; Delete removes a letter; Escape clears
      the text, then closes; with no match the release switches nowhere; no typed key reaches an app.
- [ ] Pausing 3 seconds enlarges the latest preview inside WindowHop without activating,
      raising, focusing, reordering, or moving the target window.
- [ ] Rapid navigation cancels stale dwell work; navigating away closes the enlarged view;
      a closed target selects a valid neighbor without crashing.
- [ ] Sticky mode ignores modifier release and confirms/cancels only through its explicit
      controls.
- [ ] The configured ⌘Tab sequence never leaks key-down or key-up events to the native
      app switcher during forward/reverse, rapid, repeated, cancel, or Settings flows.
- [ ] Disable/enable, shortcut reassignment, relaunch, sleep, and wake leave one active
      event tap with no obsolete chord interception.
- [ ] Disable during a close confirmation, re-enable: the next ⌘Tab and Open WindowHop
      sessions are visible.
- [ ] With Show Dock icon on, the menu bar offers WindowHop › Services, Hide WindowHop (⌘H),
      Hide Others (⌥⌘H), Show All, Window › Zoom (dimmed for Settings), and Help › Report an
      Issue…; ⌘C ⌘V ⌘A work in a Settings text field and ⌘W closes Settings in both Dock
      icon modes.
- [ ] WindowHop › About WindowHop opens Settings on the About pane (also when Settings is
      already open on another pane); its version, build, release date and copyright line
      match the bundle's `Info.plist`.

### Window inclusion

- [ ] Current defaults show normal windows on all visited Spaces/displays while excluding
      minimized, hidden-app, and PiP windows.
- [ ] Each opt-in takes effect without relaunch and does not duplicate tab groups or admit
      menus, tooltips, system overlays, or WindowHop helper UI.
- [ ] Identical-title windows stay distinct; Safari tab counts remain metadata, not entries.
- [ ] Other-Space and other-display toggles rebuild the list correctly.
- [ ] Two extended displays, two apps with one window on each display ([#41](https://github.com/martonpaulo/windowhop/issues/41)): switching to
      one app's window on display A leaves display B's front window where it was. Without a
      second monitor, `scripts/lib/capture-display.m` adds one; the probe that measured this is
      described in issue [#41](https://github.com/martonpaulo/windowhop/issues/41).

- [ ] With Tabs of the current app on and a shortcut recorded ([#192](https://github.com/martonpaulo/windowhop/issues/192)), in a Chromium browser,
      Safari and Finder: the list shows every tab of every listed window and starts on the current
      one; choosing a tab of a window behind another selects it and brings that window forward;
      Escape changes nothing. With the switch off, the same keys reach the app.

### Visuals and accessibility

- [ ] App Icons has no unselected border; its selected state is one rounded background in
      Light and Dark Mode.
- [ ] Preview surfaces remain legible over bright/dark content; selection uses one semantic
      plate with no stacked gray/blue frames and no layout shift.
- [ ] Wide, tall, small-dialog, and display-ratio snapshots cover their card without
      distortion or empty bands; only the canvas has rounded corners ([#127](https://github.com/martonpaulo/windowhop/issues/127)).
- [ ] Loading, permission-blocked, unavailable, and loaded cards retain identical canvas,
      badge, title, Close, selection, and hit-test geometry.
- [ ] Close is fully drawn and centered on the loaded canvas origin; the Settings control
      stays hidden in unhovered cycling, appears on panel hover, and remains visible for a
      persistent session without reflow.
- [ ] VoiceOver announces selected title/app/tab count; keyboard focus, Increase Contrast,
      Reduce Transparency, Reduce Motion, and larger accessibility text remain usable.
- [ ] Every Settings pane keeps the same window size and position, and the position survives
      relaunch; nothing is clipped, and a pane taller than the canvas scrolls instead of
      growing the window. Moved to a second display that is then disconnected, Settings
      reopens centered on the main display.
- [ ] With three or more windows of one Chromium browser — same size, and again with two of
      them stacked at the same position — each card shows its own window, and a window that
      cannot be told apart shows the skeleton rather than another window's content.

### Permissions

- [ ] App Icons works without Screen Recording.
- [ ] Not-determined Window Previews shows a static fallback rather than Loading, with one
      permission action for the panel and no per-card permission text.
- [ ] Denied/restricted state opens the correct Privacy & Security pane and never retries
      while unavailable.
- [ ] Returning after grant starts capture and replaces placeholders without movement.
- [ ] Revoking Screen Recording during a session returns to the static fallback without a
      loop or stale preview substitution.
- [ ] Accessibility revocation restores native ⌘Tab fail-safe behavior.
- [ ] With the menu bar item shown, uncheck Switch Windows with ⌘⇥, then revoke Accessibility: the item's shape and
      its accessibility label (Accessibility Inspector) change to paused, then to
      Accessibility access needed, before its menu is opened.
- [ ] The menu bar item's menu, in a light and a dark menu bar: the Switch Windows with
      <shortcut> item keeps its title and shows a checkmark only while switching is on; Check
      for Updates… and Settings… (⌘,) sit together above Quit WindowHop (⌘Q); no item has an
      icon ([#162](https://github.com/martonpaulo/windowhop/issues/162)).
- [ ] Settings → General → Launch at login follows the real login item: turn it on and off
      and check System Settings › General › Login Items each time. With Settings left open,
      remove WindowHop in Login Items and return: the toggle is off without a click. When
      macOS asks for approval, the toggle stays on, the pane says approval is pending, and
      Open Login Items Settings… opens that pane. A bare `swift build` product shows the
      toggle dimmed with the Applications-folder explanation.

### Installation, update, and TCC continuity

- [ ] The DMG file is branded in Finder icon, list, and column views; the mounted volume is
      branded on the Desktop and opens at the intended compact icon-view layout.
- [ ] Dragging the real app to the real Applications alias installs cleanly; labels and
      icons do not overlap on a second Mac/display scale.
- [ ] The 1.2.0 app and 1.3.1 candidate have identical effective designated requirements,
      Team ID, bundle/signing identifier, entitlements, and Developer ID leaf identity.
- [ ] Grant Accessibility and Screen Recording to 1.2.0, perform the automatic Sparkle
      1.2.0 → 1.3.1 update in place, and confirm both grants remain effective.
- [ ] Perform a signed 1.3.1 → test-update cycle and confirm the same grants remain.
- [ ] Replace 1.2.0 manually from the notarized DMG in Applications and confirm permissions
      remain associated with WindowHop.
- [ ] No updater helper or temporary app bundle requests application permissions.
- [ ] The notarized app/DMG validate and staple successfully; Gatekeeper accepts both; the
      updater detects 1.3.1 and rejects a tampered signature.

### Bundle identifier move (the first release after [#43](https://github.com/martonpaulo/windowhop/issues/43) only)

These replace the "grants remain" items above for that one release.

- [ ] `verify-update-continuity.sh --identifier-transition` passes for the last
      old-identifier release and the candidate; the plain mode fails for the same pair.
- [ ] A local Sparkle appcast updates the signed old-identifier release to the candidate.
      If Sparkle refuses the new identifier, stop: do not tag.
- [ ] After that update, onboarding asks for Accessibility; granting it makes ⌘Tab work.
      Window Previews asks for Screen Recording again. The old WindowHop entries in
      Privacy & Security can be removed.
- [ ] Every setting chosen in the old release (shortcuts, appearance, window filters,
      icons, update checks, Settings position and pane) is unchanged, and a second launch
      keeps later changes.
- [ ] With Launch at login on in the old release, the candidate is registered in System
      Settings › General › Login Items after one launch, with no stale second entry.
- [ ] `spctl -a -vvv` and `codesign -dvvv` on the notarized app show
      `com.martonpaulo.windowhop`.

## Historical integration evidence

### 1.2.0 candidate — 2026-07-18, macOS 26.5, Apple Silicon

- 143 tests and repository validation passed with zero warnings/failures.
- The signed 1.1.2 baseline and signed 1.2.0/10200 candidate passed the exact certificate,
  designated-requirement, Team ID, identifier, entitlement, hardened-runtime, and nested
  signature continuity validators.
- In a controlled same-path replacement, 1.1.2 discovered real windows before replacement;
  1.2.0 then reported Accessibility and Screen Recording as authorized and continued real
  discovery. The user's installed app was not modified.
- A real local Sparkle appcast updated the temporary signed 1.1.2 bundle to 1.2.0/10200;
  EdDSA verification, extraction, replacement, relaunch, final identity, and both TCC grants
  passed. A second signed 1.2.0/10200 → 10201 test-update cycle passed the same checks.
- The signed DMG passed image/branding/layout validation; its mounted app passed deep
  identity checks; a clean temporary install launched the real discovery harness; and the
  release artifact rendered all 13 privacy-safe UI captures.
- Apple notarization, stapling, Gatekeeper, public updater detection, and final downloadable
  asset checks remain release-workflow gates and are not claimed by this local candidate run.

On macOS 26.5/Apple Silicon, live development previously verified native-switcher
suppression without modifying the system symbolic hotkey, real activation on confirm,
Escape cancellation with focus unchanged, 0.0% idle CPU, and the three-path Sparkle
fixture above. A 120-tile synthetic panel first opened in about 100 ms and subsequently
updated in 1–3 ms. These historical numbers are context, not a substitute for the release
checklist above.
