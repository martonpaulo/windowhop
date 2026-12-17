# What WindowHop writes

Type: reference

Each place WindowHop writes on a Mac, as Workbench's
[disk and memory rule](https://github.com/martonpaulo/workbench/blob/main/skills/bench-project-standards/references/storage-standard.md) asks
([#143](https://github.com/martonpaulo/windowhop/issues/143)). Pictures of windows are in none of them: they
stay in memory.

| Place | Written by | Kind | Bound | How it is freed |
| --- | --- | --- | --- | --- |
| `~/Library/Preferences/com.martonpaulo.windowhop.plist` | the app, AppKit and Sparkle | the person's settings | one value for each setting, about 1 KB | Settings › Restore Defaults for the choices; the help page's uninstall steps for the file |
| `~/Library/Caches/com.martonpaulo.windowhop/` | Sparkle and the web view of its update window | rebuildable | one update archive (about 2.4 MB) and the pages of the update window; 7 MB measured on 2026-12-17 | safe to delete while WindowHop is closed; Sparkle removes old archives itself |
| `~/Library/HTTPStorages/com.martonpaulo.windowhop/` | macOS, for the update check | rebuildable | under 1 MB | safe to delete while WindowHop is closed |
| the macOS system log | the app, through `Logger` | counts and states, never a title or an app name | macOS decides | macOS removes old entries |

WindowHop has no view of these sizes: together they are under 10 MB, and the app downloads nothing but its
own updates.

In a checkout, `.build.noindex/`, `build/` and `artifacts/` hold build output, and `make clean` removes them.
