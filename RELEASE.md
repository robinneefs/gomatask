# Before GomaTask and GomaBar go public

- [x] **Performance check**, final on-screen pass with every feature in (i7-14700K, RTX 4070 Ti, 2026-12-08). Share of one core with the window open and in view: Processes 2.0%, Overview 3.7%, CPU 2.6%, Memory 3.2%, GPU 2.2%, Disk 1.8%, Network 1.9%, History 1.3%, Startup 1.3%, Services 2.7%. Window up in 0.2 s.
  - Memory: 200–235 MB resident, mostly shared graphics and Qt libraries; 77–111 MB its own, level from 15 s to over two minutes.
  - Earlier fixes kept: `nvidia-smi` runs once and stays running, and per-app GPU use is sampled only on Processes and GPU.
  - GomaBar's reader when idle: 0.1% and 12 MB of its own.
  - Hidden (parked or on another workspace), checked before the last changes: about 0.15%; only the graph totals are read.
- [ ] Check a slower machine or laptop, and a session of several hours.
- [x] Password prompts tried for real (2026-12-08): priority and port lookup.
- [x] Updates: the shell keeps running the widget it already loaded (a plugin reload doesn't help), so GomaBar offers **Restart bar** once updated.
- [x] Install and remove GomaTask through `omarchy plugin add` (2026-12-08: built in 10 s, removal clean). Not tried: a machine missing the build tools.
- [ ] Try AMD or Intel graphics and a laptop battery on real hardware.
- [x] GomaBar: `preview.png`, screenshots and README (redraw with `tools/bar-screenshots/make.sh`).
- [x] GomaTask: `preview.png`, screenshots and README (redraw with `tools/app-screenshots/make.sh`).
- [ ] Make `gomatask` and `gomabar` public, then submit both to the marketplace.
