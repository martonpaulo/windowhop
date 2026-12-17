<div align="center">

<img src="site/social-card.jpg" width="100%" alt="WindowHop: go straight to the window you want. Six open windows on a desk, with one of them selected.">

# WindowHop

Go straight to the window you want. Press ⌘Tab on your Mac to see every open window and pick the exact one. Free, open source, no tracking.

<a href="https://github.com/martonpaulo/windowhop/releases/latest"><img src="docs/readme/download.svg" height="56" alt="Download for Mac"></a>

[Website](https://windowhop.martonpaulo.com/) &nbsp; [Help](https://windowhop.martonpaulo.com/help/)

[![Downloads](https://img.shields.io/badge/dynamic/json?style=flat&labelColor=30363d&color=0a66c8&label=downloads&url=https%3A%2F%2Fwindowhop.martonpaulo.com%2Fstats.json&query=%24.downloads)](https://github.com/martonpaulo/windowhop/releases)
[![Stars](https://img.shields.io/github/stars/martonpaulo/windowhop?style=flat&labelColor=30363d&color=0a66c8&label=stars)](https://github.com/martonpaulo/windowhop/stargazers)
[![Latest release](https://img.shields.io/github/v/release/martonpaulo/windowhop?style=flat&labelColor=30363d&color=0a66c8&label=version)](https://github.com/martonpaulo/windowhop/releases/latest)
[![License](https://img.shields.io/badge/license-GPL--3.0-0a66c8?style=flat&labelColor=30363d)](LICENSE)

[![Validate](https://img.shields.io/github/actions/workflow/status/martonpaulo/windowhop/validate.yml?branch=main&style=flat&labelColor=30363d&label=validate)](https://github.com/martonpaulo/windowhop/actions/workflows/validate.yml)
[![Deploy](https://img.shields.io/github/actions/workflow/status/martonpaulo/windowhop/deploy.yml?branch=main&style=flat&labelColor=30363d&label=deploy)](https://github.com/martonpaulo/windowhop/actions/workflows/deploy.yml)
[![Released](https://img.shields.io/github/release-date/martonpaulo/windowhop?style=flat&labelColor=30363d&color=0a66c8&label=released&display_date=published_at)](https://windowhop.martonpaulo.com/release-notes/)
[![macOS 26+](https://img.shields.io/badge/macOS-26%2B-0a66c8?style=flat&labelColor=30363d)](https://www.apple.com/macos/)
[![Swift 6.2](https://img.shields.io/badge/Swift-6.2-0a66c8?style=flat&labelColor=30363d)](https://swift.org/)
[![Sparkle 2.10](https://img.shields.io/badge/Sparkle-2.10-0a66c8?style=flat&labelColor=30363d)](https://sparkle-project.org/)

</div>

## Why WindowHop

You have three browser windows open and need one of them. <kbd>⌘</kbd> <kbd>Tab</kbd> on a Mac
shows a single icon for the browser, so you open it and then look for the window.

WindowHop uses the same keys and shows **all three**. Hold <kbd>⌘</kbd>, press <kbd>Tab</kbd>
until you reach the window, and let go. You are there, even if it was on another Space or
another display.

**It is for you** if you often have several windows of the same app open. If you keep one window
per app, your Mac already does this well.

- **You choose the look.** Large icons, a picture of each window, or a compact list with full
  titles.
- **Your Mac's switcher stays safe.** When WindowHop is closed, <kbd>⌘</kbd> <kbd>Tab</kbd> works
  as it always did.
- **Nothing to sign up for.** It is free and open source, with no account and no tracking.

## Requirements

- A Mac with Apple silicon (M1 or later)
- macOS 26 or later

## Install

1. Download `WindowHop-<version>.dmg` from the
   [latest release](https://github.com/martonpaulo/windowhop/releases/latest).
2. Open the file and drag **WindowHop** to the **Applications** folder.
3. Open WindowHop from Applications. The first time, macOS asks you to confirm. The app is
   signed, and notarized by Apple.
4. When WindowHop asks for **Accessibility**, choose **Open System Settings…** and turn on
   WindowHop. macOS needs this permission before an app can see your windows and bring one
   forward.

WindowHop looks for new versions and asks before it installs one.

**If you use Homebrew**, run this in Terminal, then do step 4:

```sh
brew install --cask martonpaulo/tap/windowhop
```

If WindowHop is already in Applications, update it and run this. Homebrew then manages the app you
have, and your settings stay:

```sh
brew install --cask --adopt martonpaulo/tap/windowhop
```

## Use it

Hold <kbd>⌘</kbd> and press <kbd>Tab</kbd>. The last window you used is already selected, so one
press takes you back to it. Press <kbd>Tab</kbd> again to move on, then release <kbd>⌘</kbd>.

| Keys | What they do |
| --- | --- |
| <kbd>⌘</kbd> <kbd>Tab</kbd> | Open the switcher and select the previous window |
| <kbd>Tab</kbd> or <kbd>→</kbd> | Next window |
| <kbd>⇧</kbd> <kbd>Tab</kbd> or <kbd>←</kbd> | Previous window |
| Release <kbd>⌘</kbd>, or <kbd>Return</kbd> | Switch to the selected window |
| <kbd>Esc</kbd> | Close the switcher and stay where you are |
| <kbd>Delete</kbd> | Close the selected window (WindowHop asks first) |
| <kbd>⌘</kbd> <kbd>,</kbd> | Open Settings |
| Click a tile | Switch to that window |

**To keep the switcher open without holding a key**, press <kbd>⌥</kbd> <kbd>Tab</kbd>. It stays
until you choose a window with <kbd>Return</kbd>, <kbd>Space</kbd> or a click, or close it
with <kbd>Esc</kbd>. You can change both shortcuts in Settings → Shortcuts.

### Settings

To open Settings, press <kbd>⌘</kbd> <kbd>,</kbd> while the switcher is open, or open
WindowHop again from Applications.

- **General**: turn WindowHop on or off, open it at login, show it in the menu bar or the
  Dock, and see whether Accessibility is allowed.
- **Shortcuts**: the switcher shortcut (<kbd>⌘</kbd> <kbd>Tab</kbd>), the Open WindowHop
  shortcut (<kbd>⌥</kbd> <kbd>Tab</kbd>), the shortcut for the current app's windows
  (<kbd>⌘</kbd> <kbd>`</kbd>), an optional list of the current app's tabs with its own
  shortcut (off by default), a short delay before the switcher appears, and the
  keys you can use in it.
- **Switcher**: which windows to list (other Spaces, other displays, minimized windows,
  hidden apps, Picture in Picture), and the display the switcher opens on.
- **Appearance**: App Icons, Window Previews or List, tab counts, how long titles are
  shortened, and the sizes and spacing of the panel.
- **About**: the version, updates, and links to the website and to this repository.

**Restore Defaults…** in General puts every setting back to its default.

## Window Previews

App Icons, the default, and List need no other permission. To see a small picture of each window
instead, choose **Window Previews** in Settings → Appearance. macOS then asks for **Screen
Recording** permission.

WindowHop takes the pictures only while the switcher is open. It keeps them in memory, and
never saves them to disk or sends them anywhere. If you stay on one window for a moment
(3 seconds by default), WindowHop shows a larger picture of it. The real window does not
move until you choose it.

## Check that it works

Hold <kbd>⌘</kbd> and press <kbd>Tab</kbd>. If you see WindowHop's switcher with one tile
per window, it works. If you see Apple's app switcher instead, read the next section.

## When something does not work

| What you see | What to do |
| :--- | :--- |
| Apple's switcher opens | Open WindowHop, check that it is on in Settings → General, and that Accessibility is allowed. |
| Apple's switcher opens in a password field | Nothing is wrong. macOS protects that field. Leave it and try again. |
| A window is missing | Minimized windows, hidden apps and Picture in Picture are off by default. Turn them on in Settings → Switcher. |
| A window on another Space is missing | Visit that Space once while WindowHop is open. |
| Previews stay gray | Allow Screen Recording: use the button in the switcher, turn on WindowHop in System Settings, then come back. |
| Accessibility turns itself off | Remove WindowHop from System Settings → Privacy & Security → Accessibility. Open it from Applications and allow it again. |

If none of this helps, choose **Report a Bug…** in Settings → About, or
[report it on GitHub](https://github.com/martonpaulo/windowhop/issues/new/choose).

## Privacy

WindowHop has no account, no analytics and no advertising. The only thing it does on the internet is
look for updates. Pictures of your windows stay in memory while the switcher is open, and are never
saved or sent.

## Limitations

- Windows on a Space you have not visited since WindowHop started are not listed yet. This
  is because WindowHop uses only public Apple interfaces.
- Tab counts appear only for apps that use the standard macOS tabs.
- WindowHop does not search window titles, arrange windows, or open apps.
- English only.

## Uninstall

1. Quit WindowHop: choose **Quit WindowHop…** in Settings → General.
2. Move WindowHop from Applications to the Trash, or, if you installed it with Homebrew, run
   `brew uninstall --zap --cask windowhop`, which also removes its settings.
3. Optional: remove WindowHop from System Settings → Privacy & Security → Accessibility and
   Screen Recording.

## For developers

Build instructions, commands, the release process and the project rules are in
[CONTRIBUTING.md](CONTRIBUTING.md). The documentation for each part of the code is in
[`docs/`](docs/), and [CHANGELOG.md](CHANGELOG.md) lists every version.

## License and credits

© 2026 Marton Paulo. Licensed under [GPL-3.0](LICENSE).\
Originally based on AltTab by lwouis and contributors.

WindowHop is derived from [AltTab](https://github.com/lwouis/alt-tab-macos) by Louis Pontoise
(lwouis) and contributors, base tag `v10.12.0` (`317a485b`), with its history kept.
[UPSTREAM.md](UPSTREAM.md) has the details.
