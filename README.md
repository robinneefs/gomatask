![GomaTask, a task manager made for Omarchy, showing its Overview](preview.png)

# GomaTask

A task manager made for [Omarchy](https://omarchy.org). It finds what is slowing your computer down and stops it, with your apps grouped the way you think of them and every part of the machine charted. It follows your theme.

## Install

```bash
omarchy plugin add https://github.com/robinneefs/gomatask --enable
```

Enabling it builds the app, in about a minute, and adds it to the app launcher. Nothing needs a password. It needs `gcc`, `make`, `cmake` and Qt 6 (`qt6-base`, `qt6-declarative`, `qt6-svg`); if any are missing, a notification offers to add them.

## Everything at a glance

The **Overview** shows a bit of everything: each processor thread, memory, the graphics card, drive space, network and disk traffic, and the top apps. Click a card to open its tab.

![The Overview](docs/screenshots/overview.png)

## Find it, then stop it

Each app is one line, with its helper processes grouped under it. Select one to see what it uses, then end it, force it, suspend it or lower its priority. In a narrow window the details slide out from the side when you click an app.

![The process list with an app's details](docs/screenshots/processes.png)

## Graphs you can read

**CPU**, **Memory**, **GPU**, **Disk** and **Network** each have a tab. The lines are labelled, hovering reads any moment, and the low, average and peak are underneath. Choose each graph's height (a fixed top, or Auto) and how long it shows (1, 2 or 5 minutes). Click any value to copy it.

![The graphics card tab](docs/screenshots/charts.png)

## History

The last hour, six hours, day or week, with the busiest moments and the apps behind them. Games of five minutes or more are summed up. History is recorded by [GomaBar](#gomabar), kept on your computer, and can be switched off or cleared in Settings.

![History](docs/screenshots/history.png)

## Tools

- **What is using it?** (`Ctrl+L`): type a port such as `3000`, or a file, folder or drive, to see what holds it. Your own programs show at once; the system's need your password.
- **Priority:** Low, Normal or High. Lowering is free; raising it again asks for your password.
- **Run a command** (`Ctrl+R`), optionally in a terminal.
- **Hardware** (`Ctrl+H`, or the chip button): every part of the computer, like CPU-Z. System and motherboard, processor with its caches and features, memory, graphics and displays, drives, network, audio, USB and the other devices. Click any value to copy it, or copy a card or the whole sheet as text for a forum post or bug report. Serial numbers and addresses stay hidden, and out of what you copy, until you ask to show them. The memory modules (size, speed, maker) can only be read by an administrator, so a button asks for your password.
- **Startup apps:** what starts at login and what it costs, with a switch for each.
- **Services:** yours and the system's, with start, stop and restart.
- **Warnings:** when an app stays over a limit (25% of the processor or 8 GB for 3 minutes, all adjustable). Without GomaBar they show only while GomaTask is open.
- **Ctrl+Alt+Delete:** off until you switch it on in Settings; then it opens GomaTask in place of Omarchy's "Close all windows".

![The port lookup and Settings](docs/screenshots/tools.png)

## Your theme

![The Overview in four Omarchy themes](docs/screenshots/themes.png)

*The pictures show an invented computer.*

## Any window size

Tile it however you like. Side-by-side cards go below each other as the window narrows, the tabs and toolbar wrap onto more rows, and lists drop their least important columns first, down to 360 pixels wide.

## GomaBar

[GomaBar](https://github.com/robinneefs/gomabar) puts the readings in your bar. It is listed on its own so it works with any task manager. With both installed it opens GomaTask, records its history, watches for warnings while the app is closed, and shares the warning limits.

## Keys

| Key | Does |
|---|---|
| `/` | Filter by name, PID or command |
| `↑` `↓` | Select |
| `Enter` | Show or hide details, in a narrow window |
| `Del` | End (ask to quit) |
| `Shift+Del` | Force kill |
| `S` | Suspend or resume |
| Right click, `Menu` or `Shift+F10` | Actions for an app |
| `Tab` | All, apps or background |
| `1` – `5` | Sort by CPU, memory, GPU, disk or name |
| `Ctrl+0` – `Ctrl+9`, `Ctrl+PgUp`/`PgDn` | Switch tabs (`0` is the Overview); it always opens on the processes |
| `Esc` | Back to processes, or clear the filter |
| `Ctrl+L` | What is using a port or file |
| `Ctrl+H` | Hardware details |
| `Ctrl+R` | Run a command |
| `Ctrl+,` | Settings |
| `?` | Show the shortcuts |
| `Q` | Quit |

## What the numbers mean

- **CPU** is a share of the whole processor, so one busy thread of 16 reads as about 6%.
- **Memory** is what a process holds and shares with no other.
- **GPU** and VRAM come from `nvidia-smi` on NVIDIA. AMD and Intel cards are read from `/sys` and each app's open files, which shows only your own apps; Intel doesn't report temperature or video memory this way. AMD and Intel support hasn't been tried on real hardware yet.
- **Battery** appears on laptops, in the CPU tab and as a bar reading.
- **Disk** shows `—` for processes of other users, which can't be read, and those can't be ended either.
- Network is shown for the whole machine only.

While the pointer is over the list, rows keep their order. Click a column heading to sort by it.

## What it costs

On a desktop with an Intel i7-14700K and an NVIDIA card, with the window open, it used 1–4% of one processor thread (the Overview is the busiest, History the lightest) and 80–110 MB of memory of its own besides the shared interface and graphics libraries, holding steady over a few minutes. Parked or out of sight it drops to about 0.15%.

Left open and in use for hours, its own memory creeps up slowly: from about 86 to 118 MB over nearly five hours in one test, almost all of it in the interface's own working memory, and almost none of it while the window sat unused. The history it keeps is capped, so this is not that growing. Close and reopen it to start over; if you can pin down what causes it, please open an issue.

## Known limits

It has been used on one desktop so far: an Intel processor, an NVIDIA card and Omarchy 4.6. AMD and Intel graphics, laptop batteries, and a machine without the build tools have not been tried. If something is wrong on yours, please open an issue.

## Update

```bash
omarchy plugin update ggenie.gomatask
```

Then close GomaTask and open it again.

## Remove

```bash
~/.config/omarchy/plugins/ggenie.gomatask/install.sh --remove
omarchy plugin remove ggenie.gomatask
```

This also takes out the Ctrl+Alt+Delete shortcut. Your settings stay in `~/.config/gomatask`, and your history in `~/.local/state/gomatask`.

## Develop

```bash
bin/test                         # build and test
./install.sh                     # install this copy for yourself
tools/app-screenshots/make.sh    # redraw the pictures
```

`bar/` and `reader/` are GomaBar. `bin/release-bar` assembles its repository in `../gomabar` from them and the shared sources; edit here, not there.

`tools/app-screenshots/sweep.sh` draws every tab and dialog at many window sizes on an awkward invented computer, and lists anything that overlaps or spills. Run it after changing a layout (it needs bubblewrap).
