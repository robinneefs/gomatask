<img src="share/gomatask.svg" width="96" alt="">

# GomaTask

A task manager for Omarchy, built to find what is slowing the machine down and stop it. CPU, memory, GPU, disk and network graphs sit above a list of apps, each with its helper processes grouped under it. It follows the Omarchy theme.


## Install

As an Omarchy plugin, which builds the app when enabled (about a minute) and adds it to the launcher:

```bash
omarchy plugin add https://github.com/robinneefs/gomatask --enable
```

Or from a copy of this repository: `./install.sh`, and `./install.sh --remove` to take it out.

To remove the plugin and the app:

```bash
~/.config/omarchy/plugins/ggenie.gomatask/install.sh --remove
omarchy plugin remove ggenie.gomatask
```

## GomaBar

[GomaBar](https://github.com/robinneefs/gomabar) is the bar widget, listed separately so it can be used with any task manager. With both installed, it opens GomaTask, records its history and watches for warnings while the app is closed.

## Tabs

**Overview** (`Ctrl+0`, the GomaTask icon) shows a bit of everything at once: processor threads, memory, graphics, disks, network and the top apps. Click a card to open its tab.

The cards along the top are tabs. **Processes** is the list; **CPU**, **Memory**, **GPU**, **Disk** and **Network** each show that part in detail: every CPU thread, where memory is, the graphics card, each drive and each network link. `Ctrl+1` to `Ctrl+6` or `Ctrl+PgUp`/`PgDn` switch between them, and `Esc` returns to the processes.

## Reading the graphs

The lines on each graph are labelled. Hover to read any moment, and the low, average and peak are underneath. The two choices beside them set the **height** (a fixed top, or Auto to follow the readings; remembered for each graph) and the **time shown** (1, 2 or 5 minutes, for all of them). Click any value, on a graph or beside it, to copy it. The process list and the tab cards are left alone, since a click there selects.

## Tools

- **Priority:** set an app to Low, Normal or High in the details pane or its right-click menu. Lowering is free; raising it again asks for your password.
- **What is using it?** (`Ctrl+L`, the plug): type a port such as `3000`, or a file, folder or drive, to see which programs hold it. Your own show at once; the system's need your password.
- **Run a command** (`Ctrl+R`, the prompt): starts a program, optionally in a terminal.

## Ctrl+Alt+Delete

Switch on **Open with Ctrl+Alt+Delete** in Settings to have it open GomaTask on the process list, in place of Omarchy's "Close all windows". It is off until you ask. It adds `~/.config/hypr/gomatask.lua` and one line to `hyprland.lua`; switching it off, or removing GomaTask, takes both out.

## History, startup apps and services

- **History** charts the last hour, six hours, day or week, and names the apps that were busiest at any moment. It is recorded by GomaBar, one line a minute, in `~/.local/state/gomatask`, and can be switched off or cleared in Settings.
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
| `Ctrl+L` | What is using a port or file |
| `Ctrl+R` | Run a command |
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

When an app stays over a limit (25% of the CPU or 8 GB of memory for 3 minutes, all adjustable), GomaBar names it and the app shows a banner. Ignored apps are never mentioned again until removed from the list in settings. GomaBar does the watching while the app is closed; without it, warnings show only while the app is open.

## Settings

**Compact layout**, on by default, keeps rows small and shows PID, user, threads and VRAM columns where there is room. Turn it off for a roomier look. Settings are kept in `~/.config/gomatask/settings.ini`.

## Build

Needs `base-devel`, `cmake`, `qt6-base`, `qt6-declarative` and `qt6-svg`, all part of Omarchy.

```bash
bin/test
cmake --install build --prefix ~/.local
```

`bar/` and `reader/` are GomaBar. `bin/release-bar` assembles its repository in `../gomabar` from them and the shared sources; edit here, not there.
