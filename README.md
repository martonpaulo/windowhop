<!-- header:start: written by readme_header.py from product.json; never edit by hand -->

<div align="center">

<a href="https://windowhop.martonpaulo.com/"><img src="site/social-card.jpg" width="100%" alt="WindowHop: go straight to the window you want. Free for Mac, on Homebrew. One lit yellow window in front of three others, above a row of five tiles where one is selected."></a>

# WindowHop

Go straight to the window you want. See every open window with ⌘Tab and pick the exact one. Free for Mac, open source, no tracking.

<a href="https://github.com/martonpaulo/windowhop/releases/latest"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/readme/header/download-for-mac-dark.svg"><img src="docs/readme/header/download-for-mac-light.svg" height="66" align="middle" alt="Download for Mac"></picture></a> &nbsp; <a href="https://windowhop.martonpaulo.com/"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/readme/header/website-dark.svg"><img src="docs/readme/header/website-light.svg" height="56" align="middle" alt="Visit the Website"></picture></a>

<a href="https://github.com/martonpaulo/windowhop/releases"><picture><source media="(prefers-color-scheme: dark)" srcset="https://windowhop.martonpaulo.com/readme/downloads-dark.svg"><img src="https://windowhop.martonpaulo.com/readme/downloads-light.svg" height="36" align="middle" alt="The number of downloads on GitHub"></picture></a> &nbsp; <a href="https://github.com/martonpaulo/windowhop"><picture><source media="(prefers-color-scheme: dark)" srcset="https://windowhop.martonpaulo.com/readme/stars-dark.svg"><img src="https://windowhop.martonpaulo.com/readme/stars-light.svg" height="36" align="middle" alt="The number of stars on GitHub"></picture></a>

<a href="https://github.com/martonpaulo/windowhop/releases/latest"><img src="https://img.shields.io/github/v/release/martonpaulo/windowhop?label=version&amp;style=flat&amp;labelColor=30363d&amp;color=2558cc" height="20" alt="version"></a>
<a href="https://windowhop.martonpaulo.com/release-notes/"><img src="https://img.shields.io/github/release-date/martonpaulo/windowhop?label=released&amp;style=flat&amp;labelColor=30363d&amp;color=2558cc" height="20" alt="released"></a>
<a href="https://www.apple.com/macos/"><img src="https://img.shields.io/badge/macOS-26%2B-2558cc?style=flat&amp;labelColor=30363d" height="20" alt="macOS 26+"></a>

<a href="https://github.com/martonpaulo/windowhop/actions/workflows/validate.yml"><img src="https://img.shields.io/github/actions/workflow/status/martonpaulo/windowhop/validate.yml?branch=main&amp;style=flat&amp;labelColor=30363d&amp;label=validate" height="20" alt="validate"></a>
<a href="https://github.com/martonpaulo/windowhop/actions/workflows/deploy.yml"><img src="https://img.shields.io/github/actions/workflow/status/martonpaulo/windowhop/deploy.yml?branch=main&amp;style=flat&amp;labelColor=30363d&amp;label=deploy" height="20" alt="deploy"></a>

</div>

<!-- header:end -->

## Why WindowHop

You have three browser windows open and need one of them. <kbd>⌘</kbd> <kbd>Tab</kbd> on a Mac
shows a single icon for the browser, so you open it and then look for the window.

WindowHop uses the same keys and shows **all three**. Hold <kbd>⌘</kbd>, press <kbd>Tab</kbd>
until you reach the window, and let go. You are there, even if it was on another display.

**It is for you** if you often have several windows of the same app open. If you keep one window
per app, your Mac already does this well.

- **You choose the look.** App Icons shows large icons, Window Previews a picture of each window,
  and List one row for each window.
- **Your Mac's switcher stays safe.** When WindowHop is closed, <kbd>⌘</kbd> <kbd>Tab</kbd> works
  as it always did.
- **Nothing to sign up for.** It is free and open source, with no account and no tracking.

## Requirements

- macOS 26 or later
- A Mac with Apple silicon or an Intel processor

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
  (<kbd>⌘</kbd> <kbd>`</kbd>), **Tabs of the current app**, an optional list with its own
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

- Windows on a Space you have not visited since WindowHop started are not listed. The public
  Apple interfaces WindowHop uses can tell that such a window exists, but cannot bring it
  forward or change to its Space, so a list entry would lead nowhere. Visit that Space once.
- Tab counts appear only for apps that use the standard macOS tabs.
- WindowHop does not arrange windows or open apps.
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
