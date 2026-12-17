# How macOS switches apps and windows, and what WindowHop can improve

Date: 2026-12-17. Issue: [#168](https://github.com/martonpaulo/windowhop/issues/168).

- **Target:** macOS 27.2.1 (26B131) on Apple silicon: `Dock.app`, `WindowManager.app`, AppKit and
  SkyLight.
- **Compared with:** WindowHop 2.5.0, installed and in daily use, and the source at `1433551f`.
- **Purpose:** to make the maintainer's own app work well beside the native switcher. This note
  describes behavior and interfaces. It holds no Apple code, and no private call is proposed.

How sure each statement is:

- **Measured**: a number from the system log or from a small read-only program.
- **Read**: a call path in a binary, with its address.
- **Inferred**: a conclusion from the two above that nobody watched on screen.

## WindowHop's problems today

The evidence is read-only: the system log of the last 48 hours, the crash reports, the source and
the issues. Window titles and the names of other apps are left out.

| # | Problem | Evidence | What the native switcher does | Public path |
| --- | --- | --- | --- | --- |
| P1 | A switch waits for the target window before the app comes forward | Read: `WindowActions.activate` makes two Accessibility calls, each with a 1 s limit, and only then activates the app | Makes one request to the window server and does not wait for the app | Yes, [#196](https://github.com/martonpaulo/windowhop/issues/196) |
| P2 | The order can be wrong after launch or a missed event | Read: at launch, windows are added in the order of `runningApplications`; later only focus events change the order | Asks macOS for the order each time it opens | Yes, [#198](https://github.com/martonpaulo/windowhop/issues/198) |
| P3 | A switch to another Space has never been measured for the window it lands on | Read: WindowHop raises first and activates second; the window server's rule looks at the front app | Puts the app in front first | Partly, [#199](https://github.com/martonpaulo/windowhop/issues/199) |
| P4 | Windows on a Space not visited yet are missing | `README.md` › Limitations | Its components read windows and Spaces directly from the window server | Perhaps, [#194](https://github.com/martonpaulo/windowhop/issues/194) |
| P5 | Failures leave no trace | Measured: 0 WindowHop messages stored in 48 hours; all 30 log calls use `debug`, which macOS does not store | The window server stores the reason for each request it refuses | Yes, [#200](https://github.com/martonpaulo/windowhop/issues/200) |
| P6 | The fall-back can take focus back from a third app | Read: 150 ms after a switch it checks only "is the target focused?" | The window server refuses a request older than the last user event | Yes, [#197](https://github.com/martonpaulo/windowhop/issues/197) |
| P7 | Holding Tab runs past the end of the list | Read: `SwitcherState.step` always wraps, and key repeat is not told apart | Stops at the end while the key is held; a new press wraps | Yes, [#195](https://github.com/martonpaulo/windowhop/issues/195) |
| P8 | The panel sometimes shows for a moment only | Measured: 6 of the 52 panels drawn were gone 135 ms after the session started, so they were visible for about 35 ms or less | Waits 150 ms before it draws; WindowHop's default is 100 ms | Yes, an owner decision (below) |

What is **not** a problem today:

- **Crashes and hangs:** no report names WindowHop. It appears in one memory-pressure report as a
  running process; that report does not show it being ended.
- **Refused switches:** between 2026-12-16 22:50 and 2026-12-17 15:26, WindowHop changed the front
  app 119 times. The window server refused none, and the log shows no use of the fall-back.
- **Speed in normal use:** see the timings below.

Bug issues read for context: [#38](https://github.com/martonpaulo/windowhop/issues/38) (empty list
after a lock), [#41](https://github.com/martonpaulo/windowhop/issues/41) (all windows of an app came
forward), [#136](https://github.com/martonpaulo/windowhop/issues/136) (tiles of apps that had quit),
[#156](https://github.com/martonpaulo/windowhop/issues/156) (an app that was slow at launch) and
[#174](https://github.com/martonpaulo/windowhop/issues/174) (a late fall-back). All are closed. The
open bug issue, [#171](https://github.com/martonpaulo/windowhop/issues/171), is about release notes.
[#177](https://github.com/martonpaulo/windowhop/issues/177) holds five AltTab fixes to port; one of
them, restoring a minimized window before it is raised, changes the same function as P1.

### Timings of WindowHop 2.5.0, from the log

| Step | Count | Median | 90th percentile | Maximum |
| --- | --- | --- | --- | --- |
| Session start to the app in front, panel never drawn | 77 | 78 ms | 96 ms | 110 ms |
| Session start to the panel being drawn (100 ms of it is the setting) | 52 | 114 ms | 135 ms | 171 ms |
| Session start to the request for the window list for previews | 52 | 121 ms | 144 ms | 225 ms |
| That request to its answer | 52 | 60 ms | 103 ms | 147 ms |
| That request to the first new preview | 41 | 126 ms | 206 ms | 258 ms |

- The first row includes the time the person holds the key, so it is an upper limit for WindowHop.
- Of 138 sessions in the same period, 52 (38%) drew a panel.
- The session start is **inferred**: WindowHop opens one extra window-server connection at each start,
  and that message is stored.

## 1. How apps and windows are ordered

### Dock (⌘Tab)

- **Read:** `-[ASAppSwitcher init]` (`0x100089470`) runs each time the switcher opens. It calls
  `_LSCopyApplicationArrayInFrontToBackOrder` and copies the result. Dock keeps no recency list of its
  own for the switcher.
- **Read:** while it is open, the order does not change. The switcher subscribes to one LaunchServices
  notification (code `0x102`), and its handler, `_handleCASDeath:`, removes an app.
- **Read:** the selection starts one step from the front app. On commit, `_performAction`
  (`0x10008a2f8`) calls `_CPSSetFrontProcessWithOptions` with the app, **window 0** and options
  `0x100`.
- **Read:** in SkyLight, the option names are `allWindows` (`0x100`), `causedByUser` (`0x200`),
  `noWindows` (`0x400`) and `dontUnhide` (`0x800`).
- So ⌘Tab never picks a window. It brings the app forward with all its windows, and the window that
  gets the keys is the app's own choice (**inferred**).

### WindowManager (Stage Manager)

- **Measured:** in 24 hours it logged 5,593 changes of the window server's visible window list and
  6,144 changes of its own window order. It keeps a live copy, changed by events.
- **Read:** it reads windows through `SLSWindowQuery…` and `SLSWindowIterator…`, which are private.

### AppKit (⌘`)

- **Read:** `-[NSApplication _cycleWindowsReversed:]` hands the work to
  `-[NSWMWindowCoordinator performCycleWindowsReversed:]`, which sends a transaction to WindowManager.
  On macOS 27 the app does not choose the next window itself.
- **Read:** WindowManager has separate parts for cycling in the front app and across apps, each with
  forward and backward hot keys and a key-repeat timer.
- **Not established:** the exact order it uses.

### SkyLight

- It holds the front app of each Space ("space … front connection changed"), and the window order.
- `SLSOrderFrontConditionally` compares times and apps before it moves a window, so an old click cannot
  cover a newer one.

**For WindowHop:** it keeps its own order from Accessibility events. That is needed, because no public
call gives recency by window. The public window list still gives the true front window in 0.4 ms
(median of 30 calls), so it can correct the order ([#198](https://github.com/martonpaulo/windowhop/issues/198)).

## 2. Focus on another Space or display, and why it is fast

- **Read:** the request is one message to the window server. The server changes the front app, moves key
  focus, and posts one event to the old app and one to the new app. It copies `allWindows` and
  `causedByUser` into the event for the new app.
- So the app is in front before its windows have moved. Raising them is the app's work (**inferred**).
- **Measured:** the server took 2.4 ms (median of 104) and 8.5 ms at most between WindowHop's request and
  the new app being announced.
- **Read:** when a window is ordered to the top, `pkg_space_switch_for_window_order_top` in SkyLight
  decides whether to change Space. It compares the window's app with the front app, then schedules the
  change. A second path, `PKGEnsureSpaceSwitchToActiveProcess`, runs the waiting change.
- **Read:** Dock also listens for windows ordered in on a Space that is not shown, and moves to that
  Space. Its hidden preference `workspaces-auto-swoosh` turns this off.
- **Read:** Dock passes the setting `AppleSpacesSwitchOnActivate` to the window server.
- **Read:** the server can refuse a request. Its reasons, as it logs them:
  - the request is older than the last user event or the last activation;
  - the app has no window;
  - secure text entry is active and the person did not cause the request;
  - the app is not on the session's list of permitted apps.
- **Measured:** WindowHop's `NSRunningApplication.activate()` reaches the same server function with
  window 0 and options `0x0`.
- **Read:** setting `kAXFrontmostAttribute` makes the target app call `activateWithOptions:` on itself
  with the value 3: all windows, and ignore other apps. This is the reason for the bug in
  [#41](https://github.com/martonpaulo/windowhop/issues/41), which was found there by measurement.

**For WindowHop:** the native path is fast because it never waits for the target app. WindowHop waits
for two answers from it ([#196](https://github.com/martonpaulo/windowhop/issues/196)). It also raises
before the app is in front, the opposite of what the Space rule looks at
([#199](https://github.com/martonpaulo/windowhop/issues/199)). Nothing display-specific was found in
Dock's commit: it names only the app.

## 3. Delay, key repeat and release

From Dock, read in the disassembly and in Ghidra's output:

| Behavior | Native | WindowHop |
| --- | --- | --- |
| Delay before drawing | Fixed 150 ms (`dispatch_after` with 150,000,000 ns, `0x100082874`) | 100 ms by default; Off to 500 ms |
| Start of the delay | When Dock handles the key, not when it was pressed | The same |
| Presses before drawing | Counted, then applied when it draws or on release | The same |
| Quick release | Switches without drawing | The same |
| Key held | Own timer with the person's keyboard settings; stops at the end | Uses the system's repeated key-downs; wraps |
| New press at the end | Wraps | Wraps |
| Release | Seen when the ⌘ flag is gone from a key or flag event | Seen in the flags, plus a 0.5 s check while open |
| Modifier held at release | If a modifier is down after the switch (value 3, probably Option), sends the app a `reopen` Apple event | Nothing |

- **Not found:** any wait for images before drawing. The icons come from Dock's own tiles.
- `AppSwitcher/OutOfProcessAppSwitcher` is a feature flag in Dock. When it is on, Dock does not register
  ⌘Tab. No flag file for it exists on this system, so the next macOS versions may move the switcher to
  another process. WindowHop does not depend on where it runs.

## 4. What public APIs reach

| Result | Native call | Public way | Verdict |
| --- | --- | --- | --- |
| Bring an app forward | `_CPSSetFrontProcessWithOptions` | `NSRunningApplication.activate()` | Public path |
| Bring one window forward, others stay | The same function with a window number | `kAXMainAttribute`, `kAXRaiseAction`, then `activate()` | Public path, but it waits for the app |
| Apps from front to back | `_LSCopyApplicationArrayInFrontToBackOrder` | `NSWorkspace.frontmostApplication` for the first; the order of `CGWindowListCopyWindowInfo` for apps with a visible window | Public path, in part |
| Windows from front to back | `SLSWindowQuery…` | `CGWindowListCopyWindowInfo` | Public path for the current Space |
| Windows on every Space | `SLSWindowQuery…` with Spaces | `CGWindowListCopyWindowInfo` with `.optionAll`, with no Space number | Perhaps, [#194](https://github.com/martonpaulo/windowhop/issues/194) |
| Which Space holds a window | `CGSCopySpacesForWindows` | None found | Private only |
| Change to a given Space | `CGSManagedDisplaySetCurrentSpace` | Only as a result of activating or raising | Private only |
| Event when the window order changes | `CGSRegisterConnectionNotifyProc` | None found; Accessibility events per app | Private only |
| Mark a request as made by the person | Option `causedByUser` | None found | Private only |
| Window pictures | Not studied | ScreenCaptureKit, already used | Public path |

## 5. Which issues and limits each finding touches

| Finding | Limit or issue it touches |
| --- | --- |
| The app comes forward before its windows | `docs/architecture.md` › Public-API replacements, "Focus a window"; [#177](https://github.com/martonpaulo/windowhop/issues/177) |
| `kAXFrontmostAttribute` means "all windows" | The same table; explains [#41](https://github.com/martonpaulo/windowhop/issues/41) |
| The order is asked for, not kept | `docs/architecture.md` › Window model, step 3 |
| Space rule and setting | `docs/architecture.md` › Window model, step 4 |
| All windows through the public list | `README.md` › Limitations, first item; `docs/product.md` › Use private APIs |
| Reasons for a refused request are in the log | [#157](https://github.com/martonpaulo/windowhop/issues/157) and `docs/testing.md` |
| ⌘` is decided outside the app | None; WindowHop's own ⌘` session does not use it |
| README limits on tab counts, search and language | No finding touches them |

## Findings, ranked by value for WindowHop

| Rank | Finding | Mark | Result |
| --- | --- | --- | --- |
| 1 | Native activation does not wait for the target app | Public path | [#196](https://github.com/martonpaulo/windowhop/issues/196) |
| 2 | The native order is read at each opening | Public path | [#198](https://github.com/martonpaulo/windowhop/issues/198) |
| 3 | The Space rule looks at the front app when a window is raised | Public path to test | [#199](https://github.com/martonpaulo/windowhop/issues/199) |
| 4 | WindowHop's own failures are not stored | Public path | [#200](https://github.com/martonpaulo/windowhop/issues/200) |
| 5 | The server refuses late requests, and WindowHop's fall-back goes around that | Public path | [#197](https://github.com/martonpaulo/windowhop/issues/197) |
| 6 | Windows on other Spaces are in the public window list | Public path to test | [#194](https://github.com/martonpaulo/windowhop/issues/194) |
| 7 | A held key stops at the end | Public path | [#195](https://github.com/martonpaulo/windowhop/issues/195) |
| 8 | The native delay is 150 ms | Public path | Owner decision 1 |
| 9 | Space numbers, order events, "caused by the person" | Private only | Not adopted |
| 10 | Fronting one window by number in one request | Private only | Not adopted |

## Decisions for the owner

1. **Default delay, 100 or 150 ms.** 100 ms is a recorded default
   ([#32](https://github.com/martonpaulo/windowhop/issues/32), `docs/feature-defaults.md`). With 150 ms,
   the 6 shortest panels of 52 would not have been drawn, and each panel would come 50 ms later.
   Recommended: 150 ms, the native value; only people who never changed the setting would notice.
2. **Holding Tab** ([#195](https://github.com/martonpaulo/windowhop/issues/195)). Recommended: stop at
   the end, as the native switcher does.
3. **Windows on unvisited Spaces** ([#194](https://github.com/martonpaulo/windowhop/issues/194)).
   `docs/product.md` accepts this limit. Recommended: allow the prototype, as the path is public.
4. **Considered, not recommended: ask for previews at the start of a session.** The first new preview
   would come about 100 ms earlier, but 62% of sessions never draw a panel and would do that work for
   nothing. A stored preview is already shown at once.

## Not established

These need the screen, a changed setting or an attached debugger, and none was used:

- which window and Space WindowHop lands on when the target is on another Space, for each setting;
- how long a real native ⌘Tab takes, because ⌘Tab is handled by WindowHop on this Mac;
- WindowHop's time to switch to an app that does not answer;
- the exact window order of ⌘` and of Stage Manager, as WindowManager's names are removed;
- whether `.optionAll` tells real windows on other Spaces apart, as this Mac has one Space;
- why macOS prepares a search-index entry each time WindowHop's panel is drawn. The log shows the
  attempts failing, with private content. WindowHop's source asks for no such thing.

## How it was done

**Tools.** rea 7.1.0, Ghidra 12.2 and ipsw 3.1.749 ran only in a throwaway container with no network,
a low memory limit and the system folders mounted read-only. On the host, Apple's own `llvm-objdump`,
`dyld_info`, `nm`, `strings` and `/usr/bin/log` read files and logs. No process was attached to,
changed or started, apart from the read-only program below.

**What each tool gave.**

- Ghidra decompiled the hot-key, delay, commit, key-repeat and Space functions of Dock. They agree with
  the disassembly.
- rea listed 111 Objective-C classes and 24 Swift symbols in Dock, but no method addresses. Those came
  from `dyld_info -objc`. Its first run passed the 330 s limit; a run with a longer limit finished.
- ipsw ran out of memory when it extracted SkyLight, so `dyld_info` disassembled SkyLight and AppKit
  from the shared cache on the host. ipsw read SkyLight's strings.

**Commands.**

```sh
# WindowHop's own messages: none stored. `log` alone is a zsh builtin, so use the full path.
/usr/bin/log show --last 48h --info --debug --predicate 'subsystem == "com.martonpaulo.windowhop"'
# Apple's frameworks inside WindowHop, and the window server's decisions
/usr/bin/log show --last 48h --info --debug --style ndjson --predicate 'process == "WindowHop"'
/usr/bin/log show --last 48h --info --debug --style ndjson \
  --predicate 'eventMessage CONTAINS "SetFrontProcess"'
/usr/bin/log show --last 24h --info --debug --style ndjson \
  --predicate 'process == "Dock" OR process == "WindowManager"'

# Binaries
dock=/System/Library/CoreServices/Dock.app/Contents/MacOS/Dock
xcrun dyld_info -objc "$dock"
xcrun llvm-objdump --macho --disassemble "$dock"
xcrun dyld_info -disassemble /System/Library/PrivateFrameworks/SkyLight.framework/Versions/A/SkyLight
xcrun dyld_info -disassemble /System/Library/Frameworks/AppKit.framework/Versions/C/AppKit

# In the container
analyzeHeadless /work/gp p -import /work/Dock.arm64e -noanalysis -postScript Dec.java <addresses>
rea inspect-native-dispatch-metadata /work/Dock.arm64e --json
ipsw dyld dump /dsc/dyld_shared_cache_arm64e 0x182c10000 --size 1114112
```

A 30-line Swift program called `CGWindowListCopyWindowInfo` 30 times for the visible windows and 10
times for all of them, and printed only counts and times.

**Addresses** are those of the `arm64e` part of Dock in build 26B131. They change with each macOS build.

**Clean-up.** Removed on 2026-12-17: the container, its three images, the 4.4 GB build cache, the
copied Dock binary, every disassembly and every saved log. Docker then listed no container, image or
volume, and the container runtime was stopped, as it was before.
