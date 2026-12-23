# WindowHop working rules

The rules that are WindowHop's own: build, hard rules, architecture, interface, documentation, tests
and releases ([#154](https://github.com/martonpaulo/windowhop/issues/154)). `AGENTS.md` holds the general agreements and routes here before any edit.

## Contents

- [Build and validate](#build-and-validate)
- [Hard rules](#hard-rules)
- [Architecture (see docs/architecture.md)](#architecture-see-docsarchitecturemd)
- [Sessions](#sessions)
- [User-facing feature defaults and configurability](#user-facing-feature-defaults-and-configurability)
- [Product interface and accessibility](#product-interface-and-accessibility)
- [Code, comments, and documentation](#code-comments-and-documentation)
- [Tests and validation](#tests-and-validation)
- [Git and releases](#git-and-releases)

## Build and validate

```sh
make build && make test          # must pass, zero warnings; build into .build.noindex, which Spotlight skips
make check-portable              # the half CI runs on Linux: lint, the Kit's tests, validate
make check-mac                   # the half CI runs on macOS: build, the other tests, strings-check
make validate                    # repository invariants (must pass); runs scripts/validate.sh
make strings                     # regenerate the String Catalog after a copy change
make strings-check               # fail when the catalog is out of date (CI build job)
make lint                        # SwiftLint + swift-format lint, strict (shared .swiftlint.yml/.swift-format)
make format                      # rewrite Sources/ and Tests/ with swift-format; run before committing
make check                       # build, lint, test, validate, strings-check: the gate before a commit
make help                        # every target: also app, dmg, icon, screenshots, keys, appcast, clean
make screenshots                 # published screenshots (2x; adds a temporary 2x display on a 1x Mac)
make app FORCE=1                 # .app with Sparkle + zip (scripts/package-app.sh; signed with the Developer ID)
make dmg FORCE=1                 # app, then the DMG (scripts/make-dmg.sh)
scripts/sign-update.sh --archive <zip>  # Sparkle EdDSA attributes (login Keychain key)
```

Runtime checks (Accessibility permission is inherited when run from a trusted terminal):

```sh
.build.noindex/debug/WindowHop --dump-windows           # real discovery works?
.build.noindex/debug/WindowHop --dump-previews          # entry → captured window pairing (no image)
.build.noindex/debug/WindowHop --render-ui /tmp/shots   # switcher + settings renders, light/dark/overflow
.build.noindex/debug/WindowHop --demo-switcher [--dark] [--many]  # on-screen panel demo
.build.noindex/debug/WindowHop --updater-e2e <feed-url> # headless Sparkle end-to-end (see docs/testing.md)
.build.noindex/debug/WindowHop                          # run it; diagnose input/session behavior with:
log stream --level debug --process WindowHop   # unified-log debug messages (Logger, subsystem = bundle id)
```

The release scripts, `scripts/validate-site.sh`, `scripts/render-release-notes.sh`,
`scripts/render-download-count.sh`, `scripts/social-card.sh` and both `scripts/lib/capture*` files are byte-identical copies of Workbench's `bench-release` assets:
never edit them here; change the callers, or change them upstream and copy again.

Keep task logs in `artifacts/` (gitignored). Inspect a failed log before rerunning.

## Hard rules

- **Public Apple APIs only.** No private frameworks, no `_`-prefixed SPI, no
  `@_silgen_name`. One recorded exception outside the app: `scripts/lib/capture-display.m`, local
  screenshot tooling that is never compiled into WindowHop, uses the private
  `CGVirtualDisplay` class to create a temporary 2x display (Decided on [#116](https://github.com/martonpaulo/windowhop/issues/116)). AX attribute *strings* not in headers (e.g. `AXFullScreen`) are fine.
  For the same reason, so are the undeclared `com.apple.screenIsLocked` /
  `com.apple.screenIsUnlocked` names observed through the public
  `DistributedNotificationCenter` (`WindowHopAccessibility/SessionMonitor.swift`); if they stop firing,
  behavior falls back to not knowing the lock state (Decided on [#38](https://github.com/martonpaulo/windowhop/issues/38)).
- **Every release runs on macOS 26.0 and later** (Decided on [#201](https://github.com/martonpaulo/windowhop/issues/201)). Only the owner raises the
  minimum; the SDK that builds the app may be newer. A macOS 27 API goes behind `#available`,
  with a macOS 26 path that a test covers on CI's macOS 26 runner.
  Every binary in the app is universal, `arm64` and `x86_64` (Decided on [#212](https://github.com/martonpaulo/windowhop/issues/212)).
  `scripts/verify-minimum-macos.sh` refuses a packaged app that needs more or lacks a processor;
  `package-app.sh` runs it on every build.
- **Screen Recording is opt-in only**: ScreenCaptureKit may be used exclusively in
  `WindowHopCapture/PreviewProvider.swift` (validate.sh enforces this), only during an open
  session in Window Previews mode, never idle-capturing, never persisting images.
  App Icons mode (the default) must always work without the permission.
- **No polling while idle.** Observe events (AXObserver, KVO, notifications). Bounded
  timers are allowed only while a session or the onboarding window is open.
- **The event-tap callback must stay tiny and synchronous** (`EventTap.handle`): decide
  consume/pass with plain comparisons, post to main, return. Never do AX/IO there.
- **Never consume `flagsChanged` events**, and never disable the native Cmd-Tab symbolic
  hotkey. Fail-safe = if WindowHop dies, native switching works untouched.
- **One entry per top-level window; tabs are never entries** (see TabGroupResolver). The opt-in
  tabs list is a separate surface and the only place that lists tabs (Decided on [#192](https://github.com/martonpaulo/windowhop/issues/192)).
  The own-process exclusion has exactly one exception: the registered Settings window.
- **Sparkle is the only runtime dependency**, and update checks are the only permitted
  network activity. No telemetry, no analytics, no accounts, no Pro/license code.
- The bundle identifier is `com.martonpaulo.windowhop` — everywhere, always. The previous
  identifier appears only in `WindowHopKit/LegacyDomainMigration.swift` (validate.sh enforces
  this), which copies its settings domain once ([#43](https://github.com/martonpaulo/windowhop/issues/43)).
- Closing a window always goes through the confirmation dialog (Cancel is default);
  Quit is graceful termination only; Force Quit requires its own second confirmation.
- **Appearance is bounded** (Decided on [#142](https://github.com/martonpaulo/windowhop/issues/142)): the styles are the ones the Style picker
  offers: App Icons (the default), Window Previews and List (Decided on [#147](https://github.com/martonpaulo/windowhop/issues/147)), where App
  Icons keeps its large icon and List uses a fixed small one; sizes and spacing are bounded options, and theming is
  system Light/Dark only. No themes, colors, fonts, opacity or free-form styling. A bounded
  option is allowed only with a `Preferences.Defaults` value, Kit bounds (a `PointSetting` in
  `WindowHopKit/AppearanceOptions.swift`), a control in Settings → Appearance, and Restore
  Defaults coverage. This rule governs how the panel *looks*. Where the panel is drawn is
  display behavior, not appearance, and lives with the other display settings in Settings →
  Switcher (see `WindowHopKit/PanelPlacement.swift`).
- All shortcut strings render through `WindowHopKit/ShortcutFormatter` — never hardcode a
  second representation of the same key.
- All UI dimensions come from `WindowHopUI/DesignTokens.swift` — no hardcoded sizes,
  insets, radii, or font sizes in views. A user-chosen dimension is the one exception: its
  default lives in `Preferences.Defaults`, its bounds in its Kit `PointSetting`, and views read
  it from `Preferences`, never from a token or a literal ([#142](https://github.com/martonpaulo/windowhop/issues/142)).
- Official releases are signed with one stable Apple-issued Developer ID Application
  identity (`DEVELOPER_ID_CERT_P12`), notarized and stapled, so the TCC Accessibility
  grant survives updates — never ship ad-hoc, self-signed, or unnotarized releases.

## Architecture (see docs/architecture.md)

- There are no singletons: `AppDelegate` is the composition root and passes every
  long-lived object through initializers (docs/architecture.md › Composition root).
- `WindowHopKit` (`Sources/WindowHopKit/`, the Core) — pure logic in its own target with
  no dependencies. All business rules live here (eligibility, MRU, title fallback,
  tab-group resolution, PiP detection, preview-result ledger, session state machine,
  shortcut model, settings defaults). New behavior rules go here **with unit tests** in
  `Tests/WindowHopKitTests/`, which depends only on the Kit (and the test-only
  `WindowHopTestSupport`, the one maker of `UserDefaults` suites in tests).
  - **Linux first** ([#191](https://github.com/martonpaulo/windowhop/issues/191)): what can build and be tested on Linux does, in the Kit. Only
    code that needs an Apple framework stays in a Mac module, with its system call behind a
    value or a closure the Kit's rule takes. What the Kit uses and Linux lacks is in
    `WindowHopKit/LinuxPlatform.swift`; `import CoreGraphics` goes inside
    `#if canImport(CoreGraphics)`, and only in a file that uses `CGEventFlags`
    or `CGEventType`.
  - `scripts/swift_layers.py`, an unchanged Workbench copy, fails a module that depends on or
    imports the wrong side; its rules are in `scripts/swift_layers.json`.
  - **Kit import contract** (`scripts/validate.sh` enforces it): `Foundation`;
    `CoreGraphics` for `CGEventFlags` and `CGEventType` only (Foundation has `CGRect` and the other geometry);
    `Observation` (the `@Observable` `Preferences`, [#101](https://github.com/martonpaulo/windowhop/issues/101)); and `Synchronization`
    (a standard-library module, used by `ShortcutFormatter`'s `Mutex`). No AppKit, AX,
    `NSWorkspace`, ScreenCaptureKit or Sparkle. This diverges from the shared
    "a Kit imports only Foundation" rule, because the issue's "no AppKit, AX or Sparkle
    imports beyond value types" already admits CoreGraphics value types; wrapping
    `CGEventFlags` and `CGRect` in Kit-owned types was rejected as churn with no safety
    gain ([#100](https://github.com/martonpaulo/windowhop/issues/100)).
  - Every file outside the Kit imports it explicitly (`import WindowHopKit`), never
    through `@_exported import`.
- The Mac modules are one per system service, one for the views and `WindowHopCore` to connect them;
  [architecture.md](architecture.md) has the table. A new system call goes in the adapter of its
  service, and a view gets it through a port, never by importing the adapter.
- `WindowStore` is the main-thread source of truth; `AXNotificationRouter` carries AX events from
  their thread through the reads queue to main. `EventTap` has the modes off, watching,
  sessionHeld, sessionSticky and passthrough; `SwitcherSession` (Kit) runs the
  session on main, and a new step goes there with a test; `SwitcherController` only connects it to the Mac.

Threading: AX reads/actions on `BackgroundWork` queues, never the main thread; state
mutation and UI on main only. The Swift 6 language mode checks this: main-thread owners
are `@MainActor` (see docs/architecture.md › Concurrency).

## Sessions

Two explicit session modes share one pure state machine (`SwitcherState`):
- **held** (`⌘Tab`): modifier release activates; guarded by a session-scoped timer.
- **sticky** (`Open WindowHop` shortcut, or after a close confirmation): modifier
  release is meaningless; Return/Space/click/Escape end it.
Fixing one mode must not silently change the other — both are covered by tests.

## User-facing feature defaults and configurability

For every new user-facing behavior or presentation feature:

- Explicitly define its default value.
- Decide whether it should be configurable by the user and record that decision in
  implementation notes or product documentation.
- Prefer a Settings option when both enabled and disabled states are legitimate user
  preferences.
- Do not add settings for bug fixes, security behavior, internal implementation details,
  mandatory accessibility behavior, or features with only one valid outcome.
- Store defaults in `WindowHopKit/Preferences.Defaults`. Do not duplicate fallback values in
  views, services, tests, shortcut registration, or migration code.
- Persist configurable preferences through the existing typed `Preferences.Key`
  infrastructure and keep `Preferences` as the runtime source of truth.
- Preserve existing user choices during upgrades; migration may change a stored value
  only when the old representation is obsolete or invalid.
- Add every configurable preference to `Preferences.configurableKeys` so Restore Defaults
  picks it up, except a value that mirrors a system registration (launch at login), which
  the key-contract test lists explicitly. Reset must not change permissions, identity,
  build metadata, caches, system registrations, or non-preference user data.
- Add default, migration, persistence, runtime-update, and reset coverage as applicable.
- Update the Settings-related pull-request checklist whenever this contract evolves.

Features that are intentionally non-configurable must say why in the task implementation
notes. A missing configurability decision is a review failure.

## Product interface and accessibility

- Accessibility evidence is automated and inspectable: semantics, roles, names and states,
  focus and keyboard order, contrast, and automated audits. Manual screen-reader passes are
  not run; the owner accepts that gap, recorded once in `docs/product.md` under
  `## Accepted evidence gaps`. A missing screen-reader pass never blocks completion, and an
  old criterion that asks for one is struck with a link to that line.
- Keep visible copy in the String Catalog: every user-visible string goes through
  `String(localized:)` or a SwiftUI localizable literal, never a plain `String` literal.
  Log messages, harness output, defaults keys, identifiers, URLs, key glyphs and the bare
  product name stay plain. Interpolate an integer as `String(n)`, since `String(localized:)`
  formats numbers for the user's locale.
- Published screenshots come from `scripts/capture-screenshots.sh` and must never show the
  user's personal windows. It drives `--demo-switcher` on screen and
  captures each window with `screencapture -l<windowid>`, which is what gives the published
  images their rounded corners, real glass material, drop shadow, and elevation. The capture
  is taken at the backing scale of the display the window is on, so it must be 2x: when every
  display is 1x, the script creates a temporary 2x virtual display
  (`scripts/lib/capture-display.m`) and the demos draw there. `--render-ui` stays the offscreen layout/regression harness — it has no
  shadow and no rounded corners, so it is not a source of published images.

## Code, comments, and documentation

- GPL-3.0 with AltTab attribution is non-negotiable; update `UPSTREAM.md` when porting
  upstream rules (include the upstream commit hash). Never remove upstream notices.
- A decision is consequential when reversing it later would cost real work or surprise a user: for
  example, what opens at launch, the supported OS floor, or a data-retention choice. Cite the issue
  beside the rule as `Decided on #N`; an ADR in `docs/adr/` owns an architectural decision, and its
  index row links the ADR.
- Keep the README easy to scan: benefit, behavior, requirements, install, usage, validation,
  privacy, limitations, landing page, download. It opens with the social card
  (`site/social-card.jpg`) and shows no screenshots; screenshots belong to the landing page.
  Its header, between the two `header:` marker lines, and every file of `docs/readme/header/` come from
  `product.json` through Workbench's `readme_header.py write`: change the record, never the header
  ([#213](https://github.com/martonpaulo/windowhop/issues/213)).
  Use badges and statistics only when they improve comprehension and can stay current.
- Maintain `CHANGELOG.md` in Keep a Changelog format. User-visible changes go under
  `[Unreleased]` when they land, and the release renames that section to the version.
- Preserve the approved `WindowHop` README heading. Give every new or materially edited
  fenced block an explicit language; leave unrelated historical formatting alone.

## Tests and validation

- A behavioral bug fix includes a regression test proven to fail without the fix: run it
  against the unfixed code and see it fail before committing.
- Once stable, run `swift build && swift test` plus `make validate` — both must pass with
  zero warnings before a commit.
- When a change alters behavior, run the real app with its native diagnostics (the runtime
  check flags above, `log stream --level debug --process WindowHop`) and observe the changed
  behavior. Green tests are not seeing it run.
- Local browser checks of the website (`docs/website.md`) stay inside these limits:
  - during iteration, check one engine and only the affected pages;
  - run browser automation with one worker;
  - check `uptime` before launching a browser, and do not launch one while the 1-minute load
    average is above 8; wait for the load to fall;
  - run the full two-engine check only as the final step before commit.

## Git and releases

- End a commit subject with its issue number when the commit belongs to one:
  `feat: add the export button (#54)`. Use the issue number, never the pull request's, and
  leave the suffix off when there is no issue.
- Merge a branch with all of its commits: `gh pr merge <number> --merge --delete-branch`.
  Never squash — it discards the one-commit-per-concern history and every issue suffix but one.
  This covers bot pull requests too.
- Close an issue resolved as `completed` only with one signed closing comment on the issue that
  names the resolving commit, what was verified (checks, tests, manual runs), and what was not
  verified. The `bench-github-publishing` skill owns the format.
- Release flow: bump with `scripts/bump-version.sh X.Y.Z` (and the site's version, as `docs/website.md`
  describes: `site-source/site.json`, then `site.mjs build`), build and validate
  from a clean tree, rehearse signing and notarization locally with `scripts/` when needed,
  then tag `vX.Y.Z` → `.github/workflows/release.yml`, which signs, notarizes, publishes, and
  commits the appcast entry. Verify the install and Sparkle update paths and the published
  download surfaces.
- Pass `-R martonpaulo/windowhop` to `gh`; without it the wrong repository can be selected.
