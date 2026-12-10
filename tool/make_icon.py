"""Genera el ícono de GameShelf (misma familia que el de ComicShelf):
fondo morado plano, dos lomos de estante, una G gruesa y una cruceta."""
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw

OUT = Path(sys.argv[1])
OUT.mkdir(parents=True, exist_ok=True)

BG = "#7C4DFF"
INK = "#0A0A0A"
CX, CY = 565, 512
R_OUT, R_IN = 280, 135
OPEN = 40  # grados de abertura arriba a la derecha


def pt(r, deg):
    a = math.radians(deg)
    return (CX + r * math.cos(a), CY - r * math.sin(a))


def shapes():
    """Polígonos del dibujo en coordenadas de 1024x1024."""
    steps = 160
    ring = [pt(R_OUT, OPEN + (360 - OPEN) * i / steps) for i in range(steps + 1)]
    ring += [pt(R_IN, 360 - (360 - OPEN) * i / steps) for i in range(steps + 1)]
    spines = [
        [(195, 232), (223, 232), (223, 792), (195, 792)],
        [(242, 232), (270, 232), (270, 792), (242, 792)],
    ]
    # Barra de la G: entra desde el borde derecho hacia el centro.
    bar = [(640, 452), (CX + R_OUT, 452), (CX + R_OUT, 512), (640, 512)]
    # Cruceta de control al centro.
    dx, dy, arm, w = 548, 512, 62, 22
    dpad = [
        (dx - w, dy - arm), (dx + w, dy - arm), (dx + w, dy - w),
        (dx + arm, dy - w), (dx + arm, dy + w), (dx + w, dy + w),
        (dx + w, dy + arm), (dx - w, dy + arm), (dx - w, dy + w),
        (dx - arm, dy + w), (dx - arm, dy - w), (dx - w, dy - w),
    ]
    return [ring, *spines, bar, dpad]


def transform(polys, scale):
    """Escala alrededor del centro del lienzo (para la capa adaptable)."""
    if scale == 1:
        return polys
    # Centra el dibujo (su centro visual está en x≈520).
    return [
        [(512 + (x - 520) * scale, 512 + (y - 512) * scale) for x, y in p]
        for p in polys
    ]


def svg(polys, background):
    body = "\n".join(
        '  <polygon fill="{}" points="{}"/>'.format(
            INK, " ".join(f"{x:.1f},{y:.1f}" for x, y in p)
        )
        for p in polys
    )
    bg = f'  <rect width="1024" height="1024" fill="{BG}"/>\n' if background else ""
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" '
        'width="1024" height="1024">\n' + bg + body + "\n</svg>\n"
    )


def png(polys, background, size=1024, ss=4):
    big = size * ss
    img = Image.new("RGBA", (big, big), BG if background else (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    k = big / 1024
    for p in polys:
        d.polygon([(x * k, y * k) for x, y in p], fill=INK)
    return img.resize((size, size), Image.LANCZOS)


full = shapes()
fg = transform(full, 0.7)
(OUT / "icon_g.svg").write_text(svg(full, True), encoding="utf-8")
(OUT / "icon_g_foreground.svg").write_text(svg(fg, False), encoding="utf-8")
png(full, True).save(OUT / "icon_g.png")
png(fg, False).save(OUT / "icon_g_foreground.png")
print("ok")
