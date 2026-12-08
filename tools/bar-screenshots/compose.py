"""Arranges the renders into the listing pictures."""
import base64, pathlib, struct, subprocess
import sys
S = pathlib.Path(sys.argv[1])  # the work folder
RAW, OUT = S / "raw", S / "final"
BG, CARD, TEXT, DIM = "#11111b", "#181825", "#cdd6f4", "#7f849c"

def img(path, x, y, k=2 / 3):
    """A render (drawn at 3x) placed at 2x its on-screen size by default."""
    data = path.read_bytes()
    w, h = struct.unpack(">II", data[16:24])
    return (f'<image x="{x}" y="{y}" width="{w * k}" height="{h * k}" xlink:href="data:image/png;base64,{base64.b64encode(data).decode()}"/>',
            w * k, h * k)

def text(x, y, words, size=22, colour=DIM, weight=400, anchor="start"):
    return f'<text x="{x}" y="{y}" font-family="JetBrainsMono Nerd Font" font-size="{size}" font-weight="{weight}" text-anchor="{anchor}" fill="{colour}">{words}</text>'

def save(name, w, h, body):
    svg = (f'<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="{w:.0f}" height="{h:.0f}">'
           f'<rect width="100%" height="100%" fill="{BG}"/>{"".join(body)}</svg>')
    subprocess.run(["rsvg-convert", "-o", OUT / f"{name}.png"], input=svg.encode(), check=True)

def rows(name, entries, label_width=390):
    body, y, widest = [], 40, 0
    for label, path in entries:
        tag, w, h = img(path, label_width, y)
        body += [text(48, y + h / 2 + 8, label, 22, TEXT), tag]
        widest = max(widest, w)
        y += h + 18
    save(name, label_width + widest + 48, y + 22, body)

bars = RAW / "catppuccin-bars"
rows("configurations", [(label, bars / f"{n}.png") for n, label in (
    ("graphs", "Graphs"), ("numbers", "Numbers only"), ("icons", "Icons and temperatures"), ("graphics", "Graphics card"),
    ("traffic", "Network and disk"), ("mono", "No colour, dot dividers"), ("minimal", "Minimal"), ("laptop", "Laptop"),
    ("everything", "Everything at once"), ("hot", "Running hot"), ("warning", "Warning about an app"))])

rows("themes", [(label, RAW / f"{t}-theme" / "theme.png") for t, label in (
    ("catppuccin", "Catppuccin"), ("tokyo-night", "Tokyo Night"), ("gruvbox", "Gruvbox"), ("rose-pine", "Rose Pine"),
    ("catppuccin-latte", "Catppuccin Latte"))], 310)

def side_by_side(name, entries):
    body, x, tallest = [], 40, 0
    for label, path in entries:
        tag, w, h = img(path, x, 80)
        body += [text(x + w / 2, 50, label, 24, TEXT, 400, "middle"), tag]
        x += w + 36
        tallest = max(tallest, h)
    save(name, x + 4, tallest + 120, body)

cards = RAW / "catppuccin-cards"
side_by_side("popup", [("Click for details", cards / "popup.png"), ("When an app runs away", cards / "popup-warning.png")])
side_by_side("customize", [("Readings", cards / "readings.png"), ("Look", cards / "look.png"), ("Warnings", cards / "warnings.png")])

# The marketplace picture: what it is, in one look.
icon = pathlib.Path(__file__).resolve().parents[2] / "bar/icon-symbolic.svg"
png = S / "icon.png"
subprocess.run(["rsvg-convert", "-w", "384", "-o", png, icon], check=True)
body = []
tag, w, h = img(png, 70, 80, 0.4)
body += [tag, text(250, 150, "GomaBar", 72, TEXT, 700), text(252, 198, "System readings for your bar, made your way", 28)]
# What can be changed, as tags.
x, y = 70, 258
for n, words in enumerate(("11 readings", "mini graphs", "icons or words", "colour or mono", "your order", "your limits")):
    width = len(words) * 12 + 32
    if n == 3:
        x, y = 70, y + 52
    body.append(f'<rect x="{x}" y="{y}" width="{width}" height="40" rx="20" fill="#9d6cf0" fill-opacity=".16" stroke="#9d6cf0" stroke-opacity=".6"/>')
    body.append(text(x + width / 2, y + 27, words, 20, "#cdd6f4", 400, "middle"))
    x += width + 12
y += 70
for n in ("graphs", "icons", "traffic", "graphics", "numbers", "mono", "laptop", "hot", "warning"):
    tag, w, h = img(bars / f"{n}.png", 70, y)
    body.append(tag)
    y += h + 20
tag, w, h = img(cards / "popup.png", 1110, 60)
body.append(tag)
save("preview", 1110 + w + 70, max(y + 40, 60 + h + 60), body)
