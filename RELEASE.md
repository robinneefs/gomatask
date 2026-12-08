# Before GomaTask and GomaBar go public

- [x] **Performance check** (i7-14700K, RTX 4070 Ti, 2026-12-07). Share of one core while a window is open:
  - Processes about 1.4%, Overview about 3%, other tabs about 1–1.5%; Services about 2.7%. Window up in 0.2 s.
  - Fixed: `nvidia-smi` was started twice for every reading (about 2.5% by itself). It now stays running, and per-app GPU use is sampled only on Processes and GPU.
  - Memory: about 230 MB resident, mostly shared graphics and Qt libraries; 50–65 MB is its own, level after a few minutes.
  - GomaBar's reader: 0.2% and 12 MB of its own (70 MB resident); about 3% while its popup is open.
  - Hidden (parked or on another workspace): about 0.15%; only the graph totals are read.
- [ ] Check a slower machine or laptop, and a session of several hours.
- [ ] Try the two password prompts for real: raising a priority, and **Look with my password** for a system port such as 53.
- [x] Updates: the shell keeps running the widget it already loaded (a plugin reload doesn't help), so GomaBar offers **Restart bar** once updated.
- [x] Install and remove GomaTask through `omarchy plugin add` (2026-12-08: built in 10 s, removal clean). Not tried: a machine missing the build tools.
- [ ] Try AMD or Intel graphics and a laptop battery on real hardware.
- [x] GomaBar: `preview.png`, screenshots and README (redraw with `tools/bar-screenshots/make.sh`).
- [x] GomaTask: `preview.png`, screenshots and README (redraw with `tools/app-screenshots/make.sh`).
- [ ] Make `gomatask` and `gomabar` public, then submit both to the marketplace.
