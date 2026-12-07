"""Example data for GomaBar's screenshots: nothing here comes from a real machine."""
import json, math, sys, tomllib, pathlib

theme, kind = sys.argv[1], sys.argv[2]
c = tomllib.loads(pathlib.Path(f"/usr/share/omarchy/themes/{theme}/colors.toml").read_text())
pick = lambda name, n: c.get(name) or c.get(f"color{n}")
palette = {"blue": pick("blue", 4), "green": pick("green", 2), "magenta": pick("magenta", 5), "cyan": pick("cyan", 6), "yellow": pick("yellow", 3)}

def wave(mid, swing, step, shift=0):
    return [mid + swing * math.sin((i + shift) / step) + swing * 0.4 * math.sin(i / 2.3 + shift) for i in range(30)]

GB = 1e9 * 1.073741824
stats = dict(cpu=23, cpuTemperature=54, memoryUsed=11.4 * GB, memoryTotal=32 * GB, hasGpu=True, gpu=41, gpuTemperature=61,
             vramUsed=4.2 * GB, vramTotal=12 * GB, gpuWatts=118, netDown=12.4e6, netUp=0.8e6, diskRead=34e6, diskWrite=6e6)
history = dict(cpu=wave(28, 14, 3), gpu=wave(45, 20, 4, 5), memory=wave(36, 2, 6), vram=wave(35, 6, 5), gpuPower=wave(110, 30, 4),
               memoryUsed=wave(11.4 * GB, GB, 5), cpuTemperature=wave(54, 6, 4), gpuTemperature=wave(61, 5, 5),
               network=wave(9e6, 6e6, 3, 2), disk=wave(28e6, 18e6, 2, 7), battery=wave(64, 1, 9))
apps = [dict(name="Blender", cpu=18.4, memory=2.9 * GB), dict(name="Firefox", cpu=3.2, memory=1.8 * GB),
        dict(name="Steam", cpu=1.1, memory=0.9 * GB), dict(name="Hyprland", cpu=0.7, memory=0.3 * GB), dict(name="Files", cpu=0.2, memory=0.2 * GB)]
limits = dict(enabled=True, cpu=25, memory=8, minutes=3, quietGames=True, ignored=["steam", "blender"])

def r(*ids, graph=()):
    return [dict(id=i, graph=i in graph) for i in ids]

def scene(name, settings, hot=False, hog=False, battery=False, section=None):
    s = dict(stats)
    if hot: s.update(cpuTemperature=91, cpu=97)
    if battery: s.update(battery=64, batteryStatus="Discharging", hasGpu=False)
    hogs = [dict(name="Blender", process="blender", kind="cpu", value=78, seconds=320, key="1:1")] if hog else []
    return dict(name=name, settings=settings, section=section,
                preview=dict(stats=s, history=history, apps=apps, hogs=hogs, limits=limits, palette=palette))

trio = r("cpu", "gpu", "memory", graph=("cpu", "gpu", "memory"))
if kind == "bars":
    scenes = [
        scene("graphs", dict(readings=trio)),
        scene("numbers", dict(readings=r("cpu", "gpu", "memory"))),
        scene("icons", dict(readings=r("cpu", "cpuTemperature", "gpu", "gpuTemperature", "memoryUsed"), icons=True, divider="line")),
        scene("mono", dict(readings=r("cpu", "memory", "network", graph=("cpu", "network")), colors=False, divider="dot")),
        scene("graphics", dict(readings=r("gpu", "gpuTemperature", "vram", "gpuPower", graph=("gpu", "vram")), icons=True)),
        scene("traffic", dict(readings=r("network", "disk", graph=("network", "disk")), divider="line", spacing="roomy")),
        scene("minimal", dict(readings=r("cpu", "memory"), icons=True, colors=False, spacing="tight")),
        scene("everything", dict(readings=r("cpu", "cpuTemperature", "gpu", "gpuTemperature", "vram", "memoryUsed", "network", "disk", graph=("cpu", "gpu")), icons=True, divider="line", spacing="tight")),
        scene("hot", dict(readings=r("cpu", "memory", graph=("cpu",))), hot=True),
        scene("warning", dict(readings=r("cpu", "memory", graph=("cpu",))), hog=True),
        scene("laptop", dict(readings=r("cpu", "memory", "battery"), icons=True, divider="dot"), battery=True),
    ]
elif kind == "cards":
    base = dict(readings=trio)
    scenes = [scene("popup", base), scene("popup-warning", base, hog=True),
              scene("readings", dict(readings=r("cpu", "gpu", "vram", "memoryUsed", graph=("cpu",))), section="readings"),
              scene("look", dict(readings=trio, divider="line"), section="look"),
              scene("warnings", base, section="warnings")]
else:
    scenes = [scene("theme", dict(readings=trio, divider="line"))]
bg = c.get("background") or c.get("color0")
print(json.dumps(dict(scenes=scenes, background=bg, accent=c.get("accent"), foreground=c.get("foreground"))))
