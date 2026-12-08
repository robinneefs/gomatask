"""Makes the invented computer awkward, for checking layouts: many drives with
long names, many threads of two kinds, long app names, big numbers, services.

stress.py WORK, after data.py WORK.
"""
import json, pathlib, sys

work = pathlib.Path(sys.argv[1])
data = json.loads((work / "data.json").read_text())
GB = 1024 ** 3

data["processes"][1]["name"] = "a-program-with-a-remarkably-long-name-indeed"
for reading in data["readings"]:
    hardware = reading["hardware"]
    first = hardware["threads"][0]
    hardware["threads"] = [dict(first, index=n, efficiency=n >= 16, usage=100 if n % 3 == 0 else first["usage"]) for n in range(28)]
    drive = hardware["disks"][0]
    hardware["disks"] = [dict(drive, name=name, model=model, read=drive["read"] * 40, write=drive["write"] * 40) for name, model in (
        ("nvme0n1", "Samsung SSD 980 1TB"), ("nvme1n1", "Samsung SSD 970 EVO Plus 1TB"), ("sda", "Samsung SSD 870 EVO 1TB"),
        ("sdb", "Samsung SSD 850 EVO 500GB"), ("sdc", "INTEL SSDSC2BP480G4"))]
    hardware["volumes"] = [dict(path=path, type="btrfs", total=1.9e12, used=1.8e12) for path in (
        "/", "/boot", "/run/media/alex/Main Drive NVME 1TB", "/run/media/alex/Samsung SATA 500GB")]
    wired = hardware["networks"][0]
    hardware["networks"] = [dict(wired, speed=10000), hardware["networks"][1],
                            dict(wired, name="tailscale0", address="fd7a:115c:a1e0:ab12:4843:cd96:6258:1234", speed=0)]
(work / "data.json").write_text(json.dumps(data))

units = [dict(unit=f"{name}.service", load="loaded", active=active, sub=sub, description=text) for name, active, sub, text in (
    ("pipewire", "active", "running", "PipeWire Multimedia Service"),
    ("a-service-with-a-very-long-unit-name-for-testing", "active", "running", "Does a great many things and says so at length"),
    ("broken", "failed", "failed", "Something that failed"),
    ("idle", "inactive", "dead", "Something that is not running"))]
(work / "systemctl").write_text(f"""#!/bin/sh
case "$*" in
  *list-units*) echo '{json.dumps(units)}' ;;
  *) printf 'Id=pipewire.service\\nMemoryCurrent=1503238553\\n' ;;
esac
""")
(work / "systemctl").chmod(0o755)

autostart = work / "autostart"
autostart.mkdir(exist_ok=True)
for name in ("Discord", "An application with a really long name that goes on and on"):
    (autostart / f"{name.split()[0].lower()}.desktop").write_text(
        f"[Desktop Entry]\nType=Application\nName={name}\nExec=/usr/lib/some/very/long/path/to/the/program --start-minimised --and-more\n")
