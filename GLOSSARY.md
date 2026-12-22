# Glossary

The words WindowHop and its code use for one thing each.

| Term | Definition | Do not write |
| :--- | :--- | :--- |
| Switcher | The panel the shortcut opens, with one tile per top-level window. | picker, overlay, HUD |
| Tile | One window's entry in the switcher: its preview or icon, and its title. | card, cell, thumbnail (for the whole tile) |
| Window Previews | The switcher style whose tiles show a live capture of each window. | thumbnails mode |
| Thumbnail size | The width of the preview canvas inside a Window Previews tile, set in Settings › Appearance; the height keeps a 16:10 shape ([#140](https://github.com/martonpaulo/windowhop/issues/140)). Not the whole tile. | preview width, card size |
| App Icons | The switcher style whose tiles show the application's icon. | icon mode |
| Shortcut | The key combination that opens the switcher and moves through it. | hotkey, binding |
| Tabs list | The opt-in list of the tabs of the app in front, with its own shortcut ([#192](https://github.com/martonpaulo/windowhop/issues/192)). Not the switcher, whose entries are windows. | tab switcher, tab mode |
| Search | The text typed while the switcher is open, which keeps only the windows that match ([#208](https://github.com/martonpaulo/windowhop/issues/208)). It never finds apps that are not open. | filter, query, quick find |
| Tracked app | A running application whose windows WindowHop observes. | watched app, monitored process |
| Capture budget | The limit on window captures that run at once. | capture pool, throttle |
