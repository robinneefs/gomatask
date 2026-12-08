"""An invented computer: nothing here comes from a real one.

data.py WORK writes the files the screenshot tool reads, under WORK.
"""
import json, math, pathlib, random, sys, time

work = pathlib.Path(sys.argv[1])
random.seed(7)
GB = 1024 ** 3
MB = 1024 ** 2


def wave(i, mid, swing, step, shift=0.0):
    return max(0.0, mid + swing * math.sin((i + shift) / step) + swing * 0.35 * math.sin(i / 3.1 + shift))


# name, label, icon, processes, cpu, memory, VRAM MB, GPU %, disk, threads, has a window
APPS = [
    ("blender", "Blender", "blender", 1, 18.4, 3.1 * GB, 2100, 38, 4.2 * MB, 42, True),
    ("firefox", "Firefox", "firefox", 9, 4.6, 2.2 * GB, 410, 3, 0.4 * MB, 186, True),
    ("obs", "OBS Studio", "com.obsproject.Studio", 2, 3.8, 640 * MB, 380, 9, 11 * MB, 58, True),
    ("code", "VS Code", "code", 11, 1.9, 1.4 * GB, 120, 0, 0.2 * MB, 240, True),
    ("discord", "Discord", "discord", 7, 1.2, 720 * MB, 190, 1, 0, 140, True),
    ("steam", "Steam", "steam", 12, 0.9, 980 * MB, 220, 0, 0, 190, True),
    ("Hyprland", "Hyprland", "", 1, 0.8, 240 * MB, 160, 6, 0, 11, False),
    ("spotify", "Spotify", "spotify", 5, 0.6, 520 * MB, 60, 0, 0.1 * MB, 92, True),
    ("nautilus", "Files", "org.gnome.Nautilus", 1, 0.3, 160 * MB, 30, 0, 0, 14, True),
    ("quickshell", "Omarchy Shell", "", 1, 0.3, 300 * MB, 90, 0, 0, 28, False),
    ("obsidian", "Obsidian", "obsidian", 6, 0.2, 610 * MB, 70, 0, 0, 88, True),
    ("foot", "Terminal", "foot", 3, 0.2, 90 * MB, 20, 0, 0, 9, True),
    ("pipewire", "PipeWire", "", 1, 0.2, 40 * MB, 0, 0, 0, 3, False),
    ("wireplumber", "WirePlumber", "", 1, 0.1, 30 * MB, 0, 0, 0, 6, False),
    ("syncthing", "Syncthing", "", 2, 0.1, 120 * MB, 0, 0, 0.3 * MB, 21, False),
    ("NetworkManager", "NetworkManager", "", 1, 0.0, 22 * MB, 0, 0, 0, 4, False),
    ("bluetoothd", "Bluetooth", "", 1, 0.0, 8 * MB, 0, 0, 0, 2, False),
    ("sshd", "sshd", "", 1, 0.0, 9 * MB, 0, 0, 0, 1, False),
]

desktop = work / "home/.local/share/applications"
desktop.mkdir(parents=True, exist_ok=True)
processes, windows, pmon, pid = [], [], [], 900
for name, label, icon, count, cpu, memory, vram, gpu, disk, threads, window in APPS:
    if icon or label != name:
        (desktop / f"{name}.desktop").write_text(f"[Desktop Entry]\nType=Application\nName={label}\nExec={name}\nIcon={icon}\nStartupWMClass={name}\n")
    pid += random.randint(40, 900)
    root = pid
    for k in range(count):
        pid += 1 if k else 0
        share = 0.5 if k == 0 and count > 1 else (0.5 / (count - 1) if count > 1 else 1)
        processes.append(dict(pid=pid, ppid=1 if k == 0 else root, name=name, exe=f"/usr/bin/{name}",
                              command=f"/usr/bin/{name}" + ("" if k == 0 else f" --type=helper --id={k}"),
                              threads=max(1, int(threads * share)), cpu=cpu * share, memory=memory * share,
                              disk=disk * share, started=1000 + pid, uid=1000))
    if window:
        windows.append({"pid": root, "class": name})
    if vram:
        pmon.append(f"0 {root} G {gpu} 2 - - {vram} {name}")
processes.insert(0, dict(pid=1, ppid=0, name="systemd", exe="/usr/lib/systemd/systemd", command="/sbin/init",
                         threads=1, cpu=0.0, memory=12 * MB, disk=0, started=1, uid=0))

readings = []
for i in range(150):
    cpu = wave(i, 31, 14, 9)
    used = 12.4 * GB + wave(i, 0, 0.5 * GB, 30)
    threads = [dict(index=n, efficiency=False, usage=min(100, wave(i, cpu * (1.6 if n % 5 == 0 else 0.9), 18, 4 + n % 3, n * 2))) for n in range(16)]
    down, up = wave(i, 9 * MB, 7 * MB, 7), wave(i, 1.1 * MB, 0.8 * MB, 5, 3)
    read, write = wave(i, 24 * MB, 22 * MB, 4), wave(i, 9 * MB, 8 * MB, 6, 2)
    readings.append(dict(
        totals=dict(cpu=cpu, cpuTemperature=wave(i, 56, 7, 12), cpuGHz=4.85, memoryUsed=used, memoryTotal=32 * GB,
                    swapUsed=0.2 * GB, diskRead=read, diskWrite=write, netDown=down, netUp=up, uptime=3 * 3600 + 1260),
        hardware=dict(
            model="AMD Ryzen 7 7800X3D 8-Core Processor", load="2.41 2.03 1.76", threads=threads,
            memory=dict(total=32 * GB, used=used, available=32 * GB - used, free=7.9 * GB, cached=10.6 * GB,
                        shared=0.6 * GB, swapTotal=16 * GB, swapUsed=0.2 * GB),
            disks=[dict(name="nvme0n1", model="Samsung SSD 990 PRO 2TB", size=2e12, temperature=44, read=read * 0.8, write=write * 0.7),
                   dict(name="sda", model="Crucial MX500 1TB", size=1e12, temperature=33, read=read * 0.2, write=write * 0.3)],
            networks=[dict(name="enp5s0", physical=True, connected=True, address="192.168.1.20", speed=1000, down=down, up=up,
                           received=18.4 * GB, sent=2.1 * GB),
                      dict(name="wlan0", physical=True, connected=False, address="", speed=0, down=0, up=0, received=0, sent=0)],
            volumes=[dict(path="/", type="btrfs", total=1.8e12, used=0.74e12), dict(path="/boot", type="vfat", total=2.1e9, used=0.6e9),
                     dict(path="/mnt/Games", type="ext4", total=1.0e12, used=0.81e12)])))
(work / "data.json").write_text(json.dumps(dict(processes=processes, readings=readings)))

(work / "nvidia-smi").write_text(f"""#!/bin/sh
if [ "$1" = pmon ]; then
  echo '# gpu pid type sm mem enc dec fb command'
  printf '%s\\n' {' '.join(repr(l) for l in pmon)}
  exec sleep 600
fi
i=0
while true; do
  i=$((i+1))
  awk -v i=$i 'BEGIN {{ u=48+22*sin(i/11)+8*sin(i/3); printf "%d, %d, %d, 12282, %.1f, 285, %d, %d, 10501, %d, %d, NVIDIA GeForce RTX 4070\\n", u, 58+6*sin(i/17), 4300+300*sin(i/23), 120+45*sin(i/11), 34, 2610, 22, 4 }}'
  sleep 0.02
done
""")
(work / "hyprctl").write_text(f"""#!/bin/sh
case "$*" in
  *clients*) echo '{json.dumps(windows)}' ;;
  *rounding*) echo '{{"int": 8}}' ;;
  *) echo '{{}}' ;;
esac
""")
for tool in ("nvidia-smi", "hyprctl"):
    (work / tool).chmod(0o755)

state = work / "records"
state.mkdir(exist_ok=True)
now = int(time.time()) // 60 * 60
names = ["Blender", "Firefox", "OBS Studio", "VS Code", "Discord", "Steam"]
lines = {}
for m in range(60, 0, -1):
    t = now - m * 60
    busy = max(0.0, math.sin(m / 9))
    cpu = 8 + 42 * busy + random.random() * 6
    order = random.sample(names[1:], 4)
    if busy > 0.3:
        order.insert(0, "Blender")
    entry = dict(time=t, cpu=round(cpu, 1), cpuPeak=round(min(100, cpu * 1.5), 1), memory=round(36 + 9 * busy, 1),
                 gpu=round(12 + 60 * busy, 1), cpuTemperature=int(46 + 22 * busy), gpuTemperature=int(44 + 24 * busy),
                 apps=[dict(name=n, cpu=round(cpu / (k + 1.6), 1), memory=int(2.4 * GB / (k + 1))) for k, n in enumerate(order)])
    lines.setdefault(time.strftime("%Y-%m-%d", time.localtime(t)), []).append(json.dumps(entry))
for day, entries in lines.items():
    (state / f"history-{day}.jsonl").write_text("\n".join(entries) + "\n")
(state / "sessions.jsonl").write_text(json.dumps(dict(name="Hades II", seconds=4380, cpu=34, cpuHottest=71, gpu=82, gpuHottest=73, ended=now - 7200)) + "\n")
(work / "settings.ini").write_text("[General]\ncompact=true\nhistory=true\ntab=\n")
(work / "hypr").mkdir(exist_ok=True)
(work / "hypr/hyprland.lua").write_text("-- stand-in\n")
(work / "empty").mkdir(exist_ok=True)
