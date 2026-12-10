"""Propuestas de logo para GameShelf, lado a lado (misma familia que
ComicShelf: fondo plano, figura negra). Uso:

    python tool/logo_options.py assets/icon/opciones
"""
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

OUT = Path(sys.argv[1])
OUT.mkdir(parents=True, exist_ok=True)

BG = "#7C4DFF"
INK = "#0A0A0A"
SS = 4  # supermuestreo para bordes suaves
SIZE = 1024 * SS


def k(v):
    return v * SS


def P(points):
    return [(k(x), k(y)) for x, y in points]


def ring(cx, cy, r_out, r_in, start, end, steps=160):
    """Anillo de [start] a [end] grados (matemáticos, y hacia arriba)."""
    def pt(r, deg):
        a = math.radians(deg)
        return (cx + r * math.cos(a), cy - r * math.sin(a))

    outer = [pt(r_out, start + (end - start) * i / steps) for i in range(steps + 1)]
    inner = [pt(r_in, end - (end - start) * i / steps) for i in range(steps + 1)]
    return outer + inner


def plus(cx, cy, arm, w):
    return [
        (cx - w, cy - arm), (cx + w, cy - arm), (cx + w, cy - w),
        (cx + arm, cy - w), (cx + arm, cy + w), (cx + w, cy + w),
        (cx + w, cy + arm), (cx - w, cy + arm), (cx - w, cy + w),
        (cx - arm, cy + w), (cx - arm, cy - w), (cx - w, cy - w),
    ]


def spines(d):
    for x in (195, 242):
        d.rectangle([k(x), k(232), k(x + 28), k(792)], fill=INK)


def circle(d, cx, cy, r, fill):
    d.ellipse([k(cx - r), k(cy - r), k(cx + r), k(cy + r)], fill=fill)


def g_letter(d):
    """La G del ícono actual: anillo abierto arriba a la derecha y barra."""
    d.polygon(P(ring(565, 512, 280, 135, 40, 360)), fill=INK)
    d.rectangle([k(640), k(452), k(845), k(512)], fill=INK)


def opt_a(d):
    """Actual: lomos + G + cruceta."""
    spines(d)
    g_letter(d)
    d.polygon(P(plus(548, 512, 62, 22)), fill=INK)


def opt_b(d):
    """Lomos + G + botones A/B/X/Y."""
    spines(d)
    g_letter(d)
    for dx, dy in ((0, -38), (38, 0), (0, 38), (-38, 0)):
        circle(d, 545 + dx, 512 + dy, 19, INK)


def opt_c(d):
    """Control: silueta con cruceta y botones calados."""
    d.rounded_rectangle([k(250), k(360), k(774), k(610)], radius=k(125), fill=INK)
    d.ellipse([k(250), k(420), k(450), k(720)], fill=INK)
    d.ellipse([k(574), k(420), k(774), k(720)], fill=INK)
    d.polygon(P(plus(390, 485, 58, 20)), fill=BG)
    for dx, dy in ((0, -40), (40, 0), (0, 40), (-40, 0)):
        circle(d, 634 + dx, 485 + dy, 19, BG)
    circle(d, 470, 580, 26, BG)
    circle(d, 554, 580, 26, BG)


def opt_d(d):
    """Lomos + botón de encendido (la G como 'power')."""
    spines(d)
    d.polygon(P(ring(565, 530, 270, 160, 120, 420)), fill=INK)
    d.rounded_rectangle([k(530), k(205), k(600), k(500)], radius=k(35), fill=INK)


def opt_e(d):
    """Lomos + cartucho con la G en la etiqueta."""
    spines(d)
    d.polygon(
        P([(320, 200), (720, 200), (790, 270), (790, 820), (320, 820)]),
        fill=INK,
    )
    d.rectangle([k(370), k(270), k(740), k(640)], fill=BG)
    d.polygon(P(ring(555, 455, 140, 70, 40, 360)), fill=INK)
    d.rectangle([k(593), k(425), k(695), k(455)], fill=INK)
    for i in range(6):
        x = 375 + i * 62
        d.rectangle([k(x), k(700), k(x + 34), k(790)], fill=BG)


def opt_f(d):
    """Lomos + G de píxeles (8 bits)."""
    spines(d)
    rows = [
        " ######",
        "#      ",
        "#      ",
        "#   ###",
        "#     #",
        "#     #",
        " ##### ",
    ]
    cell, x0, y0 = 76, 318, 246
    for r, line in enumerate(rows):
        for c, ch in enumerate(line):
            if ch == "#":
                x, y = x0 + c * cell, y0 + r * cell
                d.rectangle([k(x), k(y), k(x + cell), k(y + cell)], fill=INK)


OPTIONS = [
    ("A", "Actual: G + cruceta", opt_a),
    ("B", "G + botones", opt_b),
    ("C", "Control", opt_c),
    ("D", "Botón de encendido", opt_d),
    ("E", "Cartucho", opt_e),
    ("F", "G de píxeles", opt_f),
]


def render(fn, size=512):
    img = Image.new("RGB", (SIZE, SIZE), BG)
    fn(ImageDraw.Draw(img))
    return img.resize((size, size), Image.LANCZOS)


def rounded(img, radius):
    mask = Image.new("L", img.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        [0, 0, img.size[0] - 1, img.size[1] - 1], radius=radius, fill=255
    )
    out = Image.new("RGBA", img.size, (0, 0, 0, 0))
    out.paste(img, (0, 0), mask)
    return out


try:
    font = ImageFont.truetype("C:/Windows/Fonts/segoeuib.ttf", 30)
    small = ImageFont.truetype("C:/Windows/Fonts/segoeui.ttf", 22)
except OSError:
    font = small = ImageFont.load_default()

tile, gap, label_h, cols = 360, 48, 70, 3
rows = math.ceil(len(OPTIONS) / cols)
W = cols * tile + (cols + 1) * gap
H = rows * (tile + label_h) + (rows + 1) * gap
sheet = Image.new("RGBA", (W, H), "#121212")
draw = ImageDraw.Draw(sheet)
for i, (key, name, fn) in enumerate(OPTIONS):
    img = render(fn)
    img.save(OUT / f"logo_{key}.png")
    x = gap + (i % cols) * (tile + gap)
    y = gap + (i // cols) * (tile + label_h + gap)
    icon = rounded(img.resize((tile, tile), Image.LANCZOS), radius=80)
    sheet.paste(icon, (x, y), icon)
    # Vista chica, como se ve en el teléfono.
    mini = rounded(img.resize((72, 72), Image.LANCZOS), radius=16)
    sheet.paste(mini, (x + tile - 72, y + tile + 8), mini)
    draw.text((x, y + tile + 10), key, font=font, fill="#B9A2FF")
    draw.text((x + 34, y + tile + 16), name, font=small, fill="#F2F2F2")
sheet.convert("RGB").save(OUT / "comparacion.png")
print(OUT / "comparacion.png")
