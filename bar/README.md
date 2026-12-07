<img src="icon.svg" width="96" alt="">

# GomaBar

CPU, GPU, memory, network, disk and battery readings in the Omarchy bar. Left click shows the busiest apps and lets you choose what the bar shows. Right click opens your task manager. It warns you about apps that keep using too much.

## Install

```bash
omarchy plugin add https://github.com/robinneefs/gomabar --enable
```

Enabling it builds a small reader for the numbers, which takes about a minute. It is installed to `~/.local/bin/gomabar` without a password. It needs `gcc`, `make`, `cmake` and Qt 6 (`qt6-base`, `qt6-declarative`, `qt6-svg`); if any are missing, a notification offers to add them.

## Update

```bash
omarchy plugin update ggenie.gomabar
```

Omarchy's shell keeps showing the version it already loaded, so GomaBar rebuilds its reader and then offers to **Restart bar**. `omarchy restart shell` does the same.

## Customize

Left click, then **Customize**: choose the readings and their graphs, how they look, and when to warn. The warning limits are shared with GomaTask, so changing them in either changes both.

## Which task manager it opens

[GomaTask](https://github.com/robinneefs/gomatask) when it is installed, otherwise btop. To use another, set **Task manager command** in the widget's settings, for example `missioncenter` or `omarchy-launch-tui htop`.

## What runs in the background

One reader, `gomabar watch`. Where GomaTask is installed it also records history, one line a minute in `~/.local/state/gomatask`. GomaTask runs no reader of its own in the background.

## Remove

```bash
~/.config/omarchy/plugins/ggenie.gomabar/build-plugin gomabar ~/.config/omarchy/plugins/ggenie.gomabar --remove
omarchy plugin remove ggenie.gomabar
```

---

This repository is generated from GomaTask's. Please report problems and send changes there.
