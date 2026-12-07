<img src="share/gomatask.svg" width="96" alt="">

# GomaTask

A task manager for Omarchy, built to find what is slowing the machine down and stop it. CPU, memory, GPU, disk and network graphs sit above a list of apps, each with its helper processes grouped under it. It follows the Omarchy theme.


## Install

On Omarchy, from a copy of this repository:

```bash
./install.sh
```

## Bar widget

`plugin/` is an Omarchy shell plugin that shows readings in the bar. Left click opens the busiest apps and lets you choose what the bar shows; right click opens GomaTask. It needs the app installed, since it reads from `gomatask watch`.

```bash
./install.sh            # build, install and add the widget; run again to update
./install.sh --remove
```

## Tabs

The cards along the top are tabs. **Processes** is the list; **CPU**, **Memory**, **GPU**, **Disk** and **Network** each show that part in detail: every CPU thread, where memory is, the graphics card, each drive and each network link. `Ctrl+1` to `Ctrl+6` or `Ctrl+PgUp`/`PgDn` switch between them, and `Esc` returns to the processes.

## History, startup apps and services

- **History** charts the last hour, six hours, day or week, and names the apps that were busiest at any moment. It is recorded by the bar widget, one line a minute, in `~/.local/state/gomatask`, and can be switched off or cleared in Settings.
- **Startup** lists what starts at login with its memory, and switches autostart entries and your own services on or off. System files are never edited.
- **Services** lists your services and the system's, with start, stop and restart. The system's ask for your password.
- **Games:** warnings stay quiet while a game fills the screen, and a game of five minutes or more is summed up afterwards.

## Keys

| Key | Does |
|---|---|
| `/` | Filter by name, PID or command |
| `↑` `↓` | Select |
| `Del` | End (ask to quit) |
| `Shift+Del` | Force kill |
| `S` | Suspend or resume |
| Right click, `Menu` or `Shift+F10` | Actions for an app |
| `Space` | Pause updates |
| `Tab` | All, apps or background |
| `1` – `5` | Sort by CPU, memory, GPU, disk or name |
| `Ctrl+1` – `Ctrl+6` | Switch tabs |
| `Esc` | Back to processes, or clear the filter |
| `Ctrl+,` | Settings |
| `?` | Show the shortcuts |
| `Q` | Quit |

## What the numbers mean

- **CPU** is a share of the whole processor, so one busy thread of 28 reads as about 3.6%.
- **Memory** is what a process holds and shares with no other.
- **GPU** and VRAM come from `nvidia-smi` on NVIDIA. AMD and Intel cards are read from `/sys` and each app's open files, which shows only your own apps; Intel doesn't report temperature or video memory this way. AMD and Intel support hasn't been tried on real hardware yet.
- **Battery** appears on laptops, in the CPU tab and as a bar reading.
- **Disk** shows `—` for processes of other users, which can't be read, and those can't be ended either.
- Network is shown for the whole machine only.

While the pointer is over the list, rows keep their order. The graphs cover the last two minutes. Click a column heading to sort by it.

## Warnings

When an app stays over a limit (25% of the CPU or 8 GB of memory for 3 minutes, all adjustable), the bar widget names it and the app shows a banner. Ignored apps are never mentioned again until removed from the list in settings. The widget does the watching while the app is closed.

## Settings

**Compact layout**, on by default, keeps rows small and shows PID, user, threads and VRAM columns where there is room. Turn it off for a roomier look. Settings are kept in `~/.config/gomatask/settings.ini`.

## Build

Needs `base-devel`, `cmake`, `qt6-base`, `qt6-declarative` and `qt6-svg`, all part of Omarchy.

```bash
bin/test
cmake --install build --prefix ~/.local
```
