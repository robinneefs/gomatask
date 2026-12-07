<img src="icon.svg" width="96" alt="">

# GomaBar

CPU, graphics, memory, network, disk and battery readings in the [Omarchy](https://omarchy.org) bar, with the busiest apps one click away and a warning when something runs away. Show as much or as little as you like. It follows your theme.

![GomaBar in several styles, with its popup](preview.png)

## Install

```bash
omarchy plugin add https://github.com/robinneefs/gomabar --enable
```

Enabling it builds a small program that takes the readings, in about a minute. It is installed to `~/.local/bin/gomabar` without a password. It needs `gcc`, `make`, `cmake` and Qt 6 (`qt6-base`, `qt6-declarative`, `qt6-svg`); if any are missing, a notification offers to add them.

## Make it yours

Pick any readings, add a small graph to any of them, choose words or icons, colour or none, dividers and spacing.

![Eleven ways to set up the widget](screenshots/configurations.png)

## Click for details

Left click shows graphs and the five busiest apps. When an app stays over a limit, the bar names it, and you can jump to it or ignore it.

![The popup, and the popup with a warning](screenshots/popup.png)

## Customize

Left click, then **Customize**: the readings, how they look, and when to warn.

![The Readings, Look and Warnings tabs](screenshots/customize.png)

## Any theme

![The widget in five Omarchy themes](screenshots/themes.png)

*The pictures show made-up readings.*

## Which task manager it opens

Right click, or **Open task manager**, opens [GomaTask](https://github.com/robinneefs/gomatask) when it is installed, otherwise btop. To use another, set **Task manager command** in the widget's settings, for example `missioncenter` or `omarchy-launch-tui htop`.

With GomaTask installed, a warning's **Show** goes straight to the app, GomaBar records the history GomaTask charts, and the two share their warning limits.

## What it costs

One background program, `gomabar watch`. On a desktop with an Intel i7-14700K it used about 0.2% of one processor thread and 12 MB of memory of its own. While the popup is open, a second one lists the apps and uses about 3%.

## Graphics cards and laptops

NVIDIA cards are read with `nvidia-smi`. AMD and Intel cards, and laptop batteries, are read from `/sys`, but haven't been tried on real hardware yet. Reports are welcome.

## Update

```bash
omarchy plugin update ggenie.gomabar
```

Omarchy's shell keeps showing the version it already loaded, so GomaBar rebuilds and then offers to **Restart bar**. `omarchy restart shell` does the same.

## Remove

```bash
~/.config/omarchy/plugins/ggenie.gomabar/build-plugin gomabar ~/.config/omarchy/plugins/ggenie.gomabar --remove
omarchy plugin remove ggenie.gomabar
```

Your settings stay in `~/.config/gomatask`, and any history in `~/.local/state/gomatask`.

---

This repository is generated from GomaTask's. Please report problems and send changes there.
