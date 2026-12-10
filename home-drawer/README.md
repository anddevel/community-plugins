# Home Drawer

Pinned desktop app grid with folders, drag-and-drop editor, and fullscreen app drawer.

## Plugin

| Field | Value |
| --- | --- |
| ID | `anddevel/home-drawer` |
| Entries | Desktop widget: `widget`, Panel: `drawer` |

## Usage

- **Desktop Widget (`widget`)**: Add it to your desktop using the Noctalia widget editor to display your pinned apps and folders in a configurable grid.
- **Fullscreen App Drawer (`drawer`)**: Open the drawer panel to search installed applications with fuzzy matching, navigate pages with arrow keys / `Page_Up` / `Page_Down`, and press `Return` or click to launch:

```sh
noctalia msg panel-toggle anddevel/home-drawer:drawer
```

- **Home Screen Editor**: Click **Edit Home** (or drag an app to the top drop zone) to arrange pinned apps, create folders by dropping an app onto another app, resize the grid (`1–12` columns, `1–10` rows), toggle icon labels, or drag tiles to the remove zone.

## Settings

| Setting | Type | Default | Description |
| --- | --- | --- | --- |
| `paged_view` | `bool` | `true` | Display apps in pages instead of continuous scrolling. |

## Notes

- Flatpak and standard XDG `.desktop` applications are supported, including `Terminal=true` apps launched via Noctalia's configured terminal.
- Launches respect Noctalia's shell-wide `shell.launch_apps_custom_command` setting (e.g. `uwsm-app -- $CMD`).
- `gtk-launch` is used only as a fallback if a saved/cached entry has no `Exec` command.
