# Home Drawer

Desktop app icons, folders, and a fullscreen app drawer for Noctalia.

## Plugin

| Field | Value |
| --- | --- |
| ID | `anddevel/home-drawer` |
| Entries | Bar widget: `bar`, Desktop widget: `widget`, Panel: `drawer` |

## Usage

- **Bar Widget (`bar`)**: Add the Home Drawer widget to any bar to open the app drawer with a single click. It defaults to a slim Android-style **Pill** handle (ideal on a separate transparent bottom bar) and can be switched to an **Icon** style or tuned via `pill_length` and `pill_thickness` in widget settings.
- **Desktop Widget (`widget`)**: Add it to your desktop using the Noctalia widget editor to display your pinned apps and folders in a configurable grid. When no apps are pinned yet, an onboarding card provides a one-click button to open the drawer. Right-click any pinned icon or folder to open a context menu with XDG Desktop Actions (`[Desktop Action ...]`), working directory (`Path=`) shortcut, optional discrete GPU launch (`switcherooctl` when installed), and quick unpin/folder actions.
- **Fullscreen App Drawer (`drawer`)**: Open the drawer to search installed applications with fuzzy matching, navigate with arrow keys / `Page_Up` / `Page_Down`, and press `Return` or click to launch. Right-click any app tile for a native context menu with XDG Desktop Actions, working directory, optional discrete GPU launch, and **Pin to Desktop**, drag any app to the top pin zone to add it to your desktop grid, or toggle the panel from a compositor keybind:

```sh
noctalia msg panel-toggle anddevel/home-drawer:drawer
```

- **Home Screen Editor**: Click **Edit Home** or right-click an app to **Pin to Desktop** and switch to the editor, drop an app onto another app to create a folder, click any item or folder in the editor to open its context menu (**Rename Folder**, **Remove Folder**, **Open**, **Unpin**), drag tiles to **Remove**, resize the grid (`1–12` columns, `1–10` rows), step **Icon** size (`24–96 px`), toggle icon **Labels**, or switch between **Pages** (paged vs. continuous scrolling).

## Settings & Notes

- **Focus existing window (`focus_existing`)**: Enabled by default. When opening an app from the desktop widget, app drawer, or editor menu, Home Drawer checks open windows via the active compositor CLI (`hyprctl`, `niri`, `swaymsg`, or `umbriel` when available) and focuses an already-open window instead of spawning a new instance. Launching specific XDG actions or **Launch on Discrete GPU** always starts a new command, and unsupported compositors fall back to launching normally.
- **Bar Pill Color (`pill_color`)**: Configurable under the bar widget's **Slim pill** settings.
- Flatpak and standard XDG `.desktop` applications are supported, including `Terminal=true` apps launched via Noctalia's configured terminal.
- Launches respect Noctalia's shell-wide `shell.launch_apps_custom_command` setting (e.g. `uwsm-app -- $CMD`).
- `gtk-launch` is used only as a fallback if a saved/cached entry has no `Exec` command.
