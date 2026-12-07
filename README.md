# GomaTask

A task manager for Omarchy, built to find what is slowing the machine down and stop it. CPU, memory, GPU, disk and network graphs sit above a list of apps, each with its helper processes grouped under it. It follows the Omarchy theme.

## Bar widget

`plugin/` is an Omarchy shell plugin that shows readings in the bar. Left click opens the busiest apps and lets you choose what the bar shows; right click opens GomaTask. It needs the app installed, since it reads from `gomatask watch`.

```bash
mkdir -p ~/.config/omarchy/plugins/ggenie.gomatask
cp -r plugin/. ~/.config/omarchy/plugins/ggenie.gomatask/
omarchy-shell shell rescanPlugins
omarchy plugin enable ggenie.gomatask
```

## Hardware views

The corner button on a tile (or `Ctrl+1` to `Ctrl+5`) shows that part in detail: every CPU thread, where memory is, the graphics card, each drive and each network link. With a view open, clicking another tile switches to it.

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
| `Esc` | Clear the filter |
| `Ctrl+,` | Settings |
| `?` | Show the shortcuts |
| `Q` | Quit |

## What the numbers mean

- **CPU** is a share of the whole processor, so one busy thread of 28 reads as about 3.6%.
- **Memory** is what a process holds and shares with no other.
- **GPU** and VRAM come from `nvidia-smi`; other graphics cards aren't read yet.
- **Disk** shows `—` for processes of other users, which can't be read, and those can't be ended either.
- Network is shown for the whole machine only.

While the pointer is over the list, rows keep their order. The graphs cover the last two minutes. Click the CPU, memory, GPU or disk tile to sort by it.

## Warnings

When an app stays over a limit (25% of the CPU or 8 GB of memory for 3 minutes, all adjustable), the bar widget names it and the app shows a banner. Ignored apps are never mentioned again until removed from the list in settings. The widget does the watching while the app is closed.

## Settings

**Compact layout** shrinks everything and adds PID, user, threads and VRAM columns. Settings are kept in `~/.config/gomatask/settings.ini`.

## Build

Needs `base-devel`, `cmake`, `qt6-base`, `qt6-declarative` and `qt6-svg`, all part of Omarchy.

```bash
bin/test
cmake --install build --prefix ~/.local
```
