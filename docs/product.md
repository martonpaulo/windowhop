# WindowHop — product definition

What this product is, who it serves, and what it will never become. Read this before proposing
a feature: if a proposal contradicts a non-goal below, the non-goal wins until this document
changes.

## Contents

- [What it is](#what-it-is)
- [Who it is for](#who-it-is-for)
- [The job](#the-job)
- [What it does](#what-it-does)
- [What it will never do](#what-it-will-never-do)
- [How you know it worked](#how-you-know-it-worked)
- [Constraints](#constraints)
- [Decision index](#decision-index)
- [Accepted evidence gaps](#accepted-evidence-gaps)
- [What this document is not](#what-this-document-is-not)

## What it is

A native macOS window switcher that gives every top-level window its own entry and activates the
exact window you select.

## Who it is for

Someone on macOS 26 or later who routinely keeps several windows of the *same* application open
— three browser windows, four terminals, two editor projects — spread across Spaces and
displays, and who switches between them dozens of times an hour by keyboard.

Not for someone who runs one window per app. For them the native switcher is already correct,
and WindowHop adds a step without removing one.

## The job

Get to one specific window immediately, without hunting for it.

**How that is done today.** Native ⌘Tab switches *applications* and lands on whichever window
that app last used, so reaching a particular window means a second move: ⌘` to cycle within the
app, or Mission Control and a mouse. Both cost a deliberate pause, and the mouse breaks a
keyboard flow.

**The honest alternative.** [AltTab](https://github.com/lwouis/alt-tab-macos) already solves
this job well, and WindowHop is derived from it. Anyone happy with AltTab has no reason to
switch. WindowHop is the deliberately smaller answer: a small presentation with three styles
(App Icons, Window Previews and List) and bounded appearance options, for people who want the behavior without a long settings
screen. That is a positioning choice, not a claim of superiority.

## What it does

- Lands on the exact window selected, including windows on another Space or another display.
- Shows one entry per top-level window. Tab groups collapse to their visible window, so a
  ten-tab Safari window is one tile, never ten.
- Finds an open window by typing: while the switcher is open, the typed text keeps only the
  windows whose title or app name matches ([#208](https://github.com/martonpaulo/windowhop/issues/208)).
- Lists the tabs of the app in front in a separate view, the tabs list, for people who turn it
  on and record a shortcut for it. It is off by default, and the switcher itself never shows
  tabs ([#192](https://github.com/martonpaulo/windowhop/issues/192)).
- Works with no Screen Recording permission at all in its default App Icons style and in List.
  Window Previews is an opt-in that captures only while the switcher is open.
- Stays out of the way when it cannot help: if WindowHop is not running, is disabled, lacks
  Accessibility, or secure input is active, native ⌘Tab behaves exactly as it always did.
- Updates in place without costing the user their Accessibility grant.

## What it will never do

Each non-goal carries the reason that makes it one. A reason that stops being true is grounds
to reopen the non-goal — an inconvenient feature request is not.

- **Manage windows.** No tiling, moving, resizing, snapping, or arranging. The job ends the
  moment the right window has focus; arranging windows is a different product with a different
  mental model, and Rectangle and Magnet already serve it.
- **Launch.** Never launching an application that is not already running. WindowHop switches
  among what exists; Spotlight, Raycast, and Alfred own launching. So the search ([#208](https://github.com/martonpaulo/windowhop/issues/208)) finds
  open windows and nothing else.
- **Ship through the Mac App Store.** The sandbox forbids the Accessibility access the entire
  product depends on, and GPL-3.0 conflicts with the App Store distribution terms. A signed,
  notarized DMG updated by Sparkle is the only channel.
- **Collect anything.** No telemetry, analytics, accounts, advertising, or paid tier. Update
  checks are the only network activity the app is permitted to make. Privacy here is a property
  users can verify by reading the source, not a promise.
- **Use private APIs.** Public Apple APIs only. This costs real capability — windows on a Space
  the user has never visited can be detected but not reached, so they stay out of the list — and the cost is accepted, because a switcher
  that breaks on a macOS update is worse than one that misses a window.
- **Localize.** English only. The copy lives in one English String Catalog ([#39](https://github.com/martonpaulo/windowhop/issues/39)), which holds no
  translation. A single maintainer cannot keep translations honest, and stale translations are
  worse than none.
- **Disable the native switcher.** The Cmd-Tab symbolic hotkey is never taken away and
  `flagsChanged` events are never consumed. If WindowHop dies mid-keystroke, the user still has
  a working switcher. This is the fail-safe the whole design is arranged around.

Bounded appearance options are allowed: a few styles and sizes in Settings → Appearance, each
with a default and fixed bounds. Themes and arbitrary styling stay out, with system Light/Dark the
only theming. That is an implementation rule in [patterns.md](patterns.md), "Appearance is
bounded", a narrower and more reversible commitment than a product non-goal.

## How you know it worked

There is no telemetry, so both signals are observed directly rather than measured remotely.

- **Daily use.** Across a normal working day the maintainer never consciously reaches for
  Apple's switcher, and never lands on a window they did not intend. Subjective, and true at
  n=1 — but it is the signal that tests the product's actual claim, and it is available today.
- **Correctness reports.** A release cycle closes with no report of a wrong window activated, a
  missing window, or a lost Accessibility grant. Baseline as of v1.5.0: no issue has ever been
  filed, so this signal is trivially met and only becomes informative once there is an audience.

Adoption numbers are explicitly not a success signal. Across thirteen releases the repository
has recorded 56 total asset downloads, which cannot distinguish a user from a Sparkle check.

## Constraints

- macOS 26 or later, on Apple silicon and Intel, in one universal app ([#212](https://github.com/martonpaulo/windowhop/issues/212)).
  Releases up to 3.0.0 run on Apple silicon only.
- Accessibility permission is mandatory; Screen Recording is optional and only for previews.
- Sparkle is the only runtime dependency.
- GPL-3.0-only, with AltTab attribution preserved in [UPSTREAM.md](../UPSTREAM.md).
- Official releases carry one stable Developer ID identity, notarized and stapled, so the TCC
  Accessibility grant survives updates.
- One maintainer. Anything that needs ongoing human upkeep — translations, a server, a support
  queue — is a cost the project cannot absorb.

## Decision index

One row per consequential decision. Each row points to the canonical rule and does not
restate it.

| Decision | Outcome | Canonical document | Deciding issue |
| --- | --- | --- | --- |
| Where the project's rules are written | The present pages until 3.0.0 is out, then decided again; not `docs/rules/` yet | [policy.md](policy.md), "Skills baseline divergence" | [#207](https://github.com/martonpaulo/windowhop/issues/207) |
| Windows on a Space not visited yet | Not listed: the public window list finds them, but no public call reaches them | [architecture.md](architecture.md), "Windows on a Space not visited yet" | [#194](https://github.com/martonpaulo/windowhop/issues/194) |
| Find a window by typing | Typing filters the open switcher by title and app name, best match selected; not configurable; launching stays out | [feature-defaults.md](feature-defaults.md), "Find a window by typing" | [#208](https://github.com/martonpaulo/windowhop/issues/208) |
| How WindowHop presents itself | The benefit first: «Go straight to the window you want», in every public text | [policy.md](policy.md), "Project identity and policy" | [#204](https://github.com/martonpaulo/windowhop/issues/204) |
| What opens at launch and reopen | Settings opens at a normal launch only on first run or when both icons are hidden; missing Accessibility opens onboarding on any launch, login included | [architecture.md](architecture.md), "Launch and reopen" | [#80](https://github.com/martonpaulo/windowhop/issues/80) |
| How settings are named in `UserDefaults` | Versioned `<name>.v1` names with a one-time tested migration; Sparkle's key keeps its name | [feature-defaults.md](feature-defaults.md), "Key names" | [#111](https://github.com/martonpaulo/windowhop/issues/111) |
| How WindowHop knows the screen is locked | The `com.apple.screenIsLocked` / `com.apple.screenIsUnlocked` distributed notifications, an exception recorded beside the AX-attribute-string rule | [patterns.md](patterns.md), "Hard rules" | [#38](https://github.com/martonpaulo/windowhop/issues/38) |
| The bundle identifier | `com.martonpaulo.windowhop`, with a one-time copy of the previous identifier's settings; permissions are granted again | [feature-defaults.md](feature-defaults.md), "Bundle identifier move" | [#43](https://github.com/martonpaulo/windowhop/issues/43) |
| Where UI text lives | One English-only String Catalog, `Support/Localizable.xcstrings`, compiled into the app at packaging; no translations | [policy.md](policy.md), "Product copy" | [#39](https://github.com/martonpaulo/windowhop/issues/39), [#161](https://github.com/martonpaulo/windowhop/issues/161) |
| Credit in Settings › About | The © line only, with the AltTab credit as text and no link to the AltTab repository; no separate header credit | [policy.md](policy.md), "Copyright" | [#123](https://github.com/martonpaulo/windowhop/issues/123), [#132](https://github.com/martonpaulo/windowhop/issues/132) |
| Appearance options | Bounded options in Settings › Appearance; no themes | [patterns.md](patterns.md), "Appearance is bounded" | [#142](https://github.com/martonpaulo/windowhop/issues/142) |
| Switcher styles | App Icons (default), Window Previews, List; List is one row per window with a fixed small icon | [patterns.md](patterns.md), "Appearance is bounded" | [#147](https://github.com/martonpaulo/windowhop/issues/147) |
| App Icons icon size | Configurable 48–128 pt, default 88 pt; text and controls keep their size | [feature-defaults.md](feature-defaults.md), "Icon size" | [#145](https://github.com/martonpaulo/windowhop/issues/145) |
| Current-app shortcut default | ⌘` is taken over while WindowHop runs, and is left unassigned when the Open WindowHop chord already uses it | [feature-defaults.md](feature-defaults.md), "Current-app shortcut" | [#138](https://github.com/martonpaulo/windowhop/issues/138) |
| Letters during a session | Each shown tile carries a letter that activates it with Option held, because a letter alone types; it was the letter alone. Not configurable, and Q, W and H are never used | [feature-defaults.md](feature-defaults.md), "Direct window selection by letter" | [#139](https://github.com/martonpaulo/windowhop/issues/139), [#208](https://github.com/martonpaulo/windowhop/issues/208) |
| Where tabs can be chosen | A separate, opt-in tabs list with its own shortcut, off by default and read through Accessibility only; tabs are never entries in the switcher | [architecture.md](architecture.md), "The tabs list" | [#192](https://github.com/martonpaulo/windowhop/issues/192) |
| How screenshots reach 2x without a Retina screen | A temporary virtual HiDPI display (`CGVirtualDisplay`, private) in local capture tooling only, never in the app | [testing.md](testing.md), screenshot requirements | [#116](https://github.com/martonpaulo/windowhop/issues/116) |
| Benefit-first description | Names all three looks: large app icons, live previews or a compact list | [policy.md](policy.md), "Project identity and policy" | [#183](https://github.com/martonpaulo/windowhop/issues/183) |
| The size of the Settings window | One fixed size for every pane, with the toolbar tabs; a longer pane scrolls | [feature-defaults.md](feature-defaults.md), "Uniform Settings pane size" | [#203](https://github.com/martonpaulo/windowhop/issues/203), replacing the fitted panes of [#121](https://github.com/martonpaulo/windowhop/issues/121) |
| The oldest macOS a release runs on | macOS 26.0, checked in the packaged app; newer features need a tested macOS 26 path | [patterns.md](patterns.md), "Hard rules" | [#201](https://github.com/martonpaulo/windowhop/issues/201) |
| Which processors a release runs on | Apple silicon and Intel, from the release after 3.0.0; it was Apple silicon only | [patterns.md](patterns.md), "Hard rules" | [#212](https://github.com/martonpaulo/windowhop/issues/212) |

## Accepted evidence gaps

- Manual screen-reader passes: not run; accepted by the owner on 2026-09-13 ([martonpaulo/skill-deck#266](https://github.com/martonpaulo/skill-deck/issues/266)).

## What this document is not

A specification. Individual requirements, acceptance criteria, and edge cases belong in issues.
Implementation rules, layer boundaries, and defaults belong in [AGENTS.md](../AGENTS.md),
[architecture.md](architecture.md), and [feature-defaults.md](feature-defaults.md).
