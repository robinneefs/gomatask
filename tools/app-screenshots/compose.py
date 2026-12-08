"""Arranges the renders into the listing pictures. compose.py WORK"""
import base64, pathlib, struct, subprocess, sys

work = pathlib.Path(sys.argv[1])
RAW, OUT = work / "raw", work / "final"
OUT.mkdir(exist_ok=True)
ROOT = pathlib.Path(__file__).resolve().parents[2]
BG, TEXT, DIM = "#11111b", "#cdd6f4", "#7f849c"


def size(path):
    return struct.unpack(">II", path.read_bytes()[16:24])


def img(path, x, y, width):
    w, h = size(path)
    height = h * width / w
    data = base64.b64encode(path.read_bytes()).decode()
    return f'<image x="{x}" y="{y}" width="{width}" height="{height}" xlink:href="data:image/png;base64,{data}"/>', height


def text(x, y, words, px=24, colour=DIM, weight=400, anchor="start"):
    return (f'<text x="{x}" y="{y}" font-family="JetBrainsMono Nerd Font" font-size="{px}" font-weight="{weight}" '
            f'text-anchor="{anchor}" fill="{colour}">{words}</text>')


def save(name, w, h, body):
    svg = (f'<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="{w:.0f}" height="{h:.0f}">'
           f'<rect width="100%" height="100%" fill="{BG}"/>{"".join(body)}</svg>')
    subprocess.run(["rsvg-convert", "-o", OUT / f"{name}.png"], input=svg.encode(), check=True)


def shrink(source, name, width=1600):
    subprocess.run(["magick", source, "-resize", f"{width}x", "-strip", OUT / f"{name}.png"], check=True)


for name, source in (("overview", "overview"), ("processes", "processes"), ("charts", "gpu"), ("history", "history")):
    shrink(RAW / "catppuccin" / f"{source}.png", name)

# The two dialogs, cut out of their windows.
for name, box in (("lookup", "1040x546+760+527"), ("settings", "840x1070+860+265")):
    subprocess.run(["magick", RAW / "catppuccin" / f"{name}.png", "-crop", box, "+repage", "-strip", work / f"{name}.png"], check=True)
a, h1 = img(work / "lookup.png", 40, 80, 728)
b, h2 = img(work / "settings.png", 804, 80, 588)
save("tools", 1432, max(h1, h2) + 120,
     [text(404, 50, "What is using a port or file?", 24, TEXT, 400, "middle"), a,
      text(1098, 50, "Settings", 24, TEXT, 400, "middle"), b])

body, themes = [], (("tokyo-night", "Tokyo Night"), ("gruvbox", "Gruvbox"), ("rose-pine", "Rose Pine"), ("catppuccin-latte", "Catppuccin Latte"))
for i, (theme, label) in enumerate(themes):
    x, y = 40 + (i % 2) * 780, 40 + (i // 2) * 540
    tag, _ = img(RAW / theme / "overview.png", x, y + 36, 744)
    body += [text(x, y + 20, label, 22, TEXT), tag]
save("themes", 1604, 1130, body)

# The marketplace picture.
icon = work / "icon.png"
subprocess.run(["rsvg-convert", "-w", "384", "-o", icon, ROOT / "share/gomatask.svg"], check=True)
mark, _ = img(icon, 70, 54, 150)
shot, height = img(RAW / "catppuccin" / "overview.png", 70, 250, 1760)
save("preview", 1900, 250 + height + 50,
     [mark, text(250, 128, "GomaTask", 72, TEXT, 700),
      text(252, 178, "A task manager for Omarchy that finds what is slowing your computer down", 28),
      f'<rect x="68" y="248" width="1764" height="{height + 4}" fill="none" stroke="#313244" stroke-width="2"/>', shot])
