#!/usr/bin/env python3
"""Generate the two procedural Roman mosaic images for ToothBrushHero.

  - MosaicFrieze: wide frieze revealed gate by gate during a session
                  (160 x 40 tesserae -> 1280 x 320 px, 4:1)
  - MosaicArena:  square arena backdrop for the "Mosaik-Werkstatt"
                  (100 x 100 tesserae -> 1000 x 1000 px)

Everything is drawn procedurally with Pillow and then rendered as tesserae
(small squares with grout gaps and deterministic colour jitter), so the
assets are reproducible and free of third-party artwork.

Usage:
    python3 scripts/generate_mosaic.py
"""

from __future__ import annotations

import math
import random
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "ToothBrushHero/Resources/Assets.xcassets"

# ---------------------------------------------------------------------------
# Palette
# ---------------------------------------------------------------------------

def hx(value: str):
    value = value.lstrip("#")
    return tuple(int(value[i : i + 2], 16) for i in (0, 2, 4))


OUTER = hx("#3A2A1C")
GOLD = hx("#E0A83D")
GOLD_LIGHT = hx("#F6D98A")
SKY_TOP = hx("#F7EDD8")
SKY_BOTTOM = hx("#EBD5AE")
FLOOR = hx("#D9B382")
FLOOR_DARK = hx("#BE9463")
TERRA = hx("#B6402C")
TERRA_DARK = hx("#7A2419")
TERRA_LIGHT = hx("#D9714F")
OPENING = hx("#6E2E22")
LINE = hx("#B08D62")
LAUREL = hx("#4F7A3E")
LAUREL_DARK = hx("#375826")
IVORY = hx("#FFF7E0")
INK = hx("#2E241B")
PINK = hx("#F0A79A")
CREST = hx("#C0392B")
CREST_DARK = hx("#8E2418")
GROUT = hx("#2E2118")


# ---------------------------------------------------------------------------
# Geometry helpers
# ---------------------------------------------------------------------------

def bezier(p0, p1, p2, p3, steps: int = 40):
    pts = []
    for i in range(steps + 1):
        t = i / steps
        mt = 1 - t
        x = mt**3 * p0[0] + 3 * mt**2 * t * p1[0] + 3 * mt * t**2 * p2[0] + t**3 * p3[0]
        y = mt**3 * p0[1] + 3 * mt**2 * t * p1[1] + 3 * mt * t**2 * p2[1] + t**3 * p3[1]
        pts.append((x, y))
    return pts


TOOTH_SEGMENTS = [
    ((50, 16), (62, 6), (84, 10), (84, 32)),
    ((84, 32), (84, 48), (78, 60), (76, 72)),
    ((76, 72), (74, 84), (68, 90), (62, 88)),
    ((62, 88), (56, 86), (54, 74), (50, 62)),
    ((50, 62), (46, 74), (44, 86), (38, 88)),
    ((38, 88), (32, 90), (26, 84), (24, 72)),
    ((24, 72), (22, 60), (16, 48), (16, 32)),
    ((16, 32), (16, 10), (38, 6), (50, 16)),
]


def tooth_points(cx: float, top: float, height: float):
    """Tooth outline in cell coordinates (same silhouette as the app)."""
    pts = []
    for p0, p1, p2, p3 in TOOTH_SEGMENTS:
        pts.extend(bezier(p0, p1, p2, p3, steps=40))
    scale = height / 72.0  # source silhouette spans y = 16...88
    return [
        (cx + (x - 50) * scale, top + (y - 16) * scale)
        for x, y in pts
    ]


def gradient_rows(width: int, height: int, top, bottom):
    """RGB image with a vertical gradient."""
    img = Image.new("RGB", (width, height), top)
    d = ImageDraw.Draw(img)
    for y in range(height):
        t = y / max(1, height - 1)
        color = tuple(round(top[i] + (bottom[i] - top[i]) * t) for i in range(3))
        d.line([(0, y), (width - 1, y)], fill=color)
    return img


# ---------------------------------------------------------------------------
# Mosaic tessera renderer
# ---------------------------------------------------------------------------

def render_tesserae(scene: Image.Image, cols: int, rows: int, cell: int, grout: int, seed: int) -> Image.Image:
    """Turn a small scene image (one pixel per tessera) into a mosaic."""
    small = scene.resize((cols, rows), Image.LANCZOS).convert("RGB")
    out = Image.new("RGB", (cols * cell, rows * cell), GROUT)
    draw = ImageDraw.Draw(out)
    rng = random.Random(seed)
    for y in range(rows):
        for x in range(cols):
            r, g, b = small.getpixel((x, y))
            # Subtle per-tessera brightness jitter gives the hand-set look.
            factor = 1.0 + rng.uniform(-0.045, 0.045)
            color = (
                max(0, min(255, round(r * factor))),
                max(0, min(255, round(g * factor))),
                max(0, min(255, round(b * factor))),
            )
            box = (
                x * cell + grout,
                y * cell + grout,
                (x + 1) * cell - grout - 1,
                (y + 1) * cell - grout - 1,
            )
            draw.rounded_rectangle(box, radius=max(1, cell // 8), fill=color)
    return out


# ---------------------------------------------------------------------------
# Shared scene parts
# ---------------------------------------------------------------------------

def draw_border(img: Image.Image, s: int, outer: int, inner: int):
    """Draw a dark outer frame and a gold inner frame (in scene pixels)."""
    w, h = img.size
    d = ImageDraw.Draw(img)
    for i in range(outer):
        d.rectangle([i * s, i * s, w - 1 - i * s, h - 1 - i * s], outline=OUTER)
    for i in range(inner):
        k = (outer + i) * s
        d.rectangle([k, k, w - 1 - k, h - 1 - k], outline=GOLD)


def draw_arches(draw: ImageDraw.ImageDraw, x0: float, x1: float, y_top: float, y_bottom: float,
                arch_w: float, gap: float, s: int, fill=OPENING, body=TERRA, highlight=TERRA_LIGHT):
    """A row of Roman arches with column highlights between them."""
    x = x0
    while x + arch_w <= x1:
        # opening: rectangle + semicircular top
        draw.rectangle([x * s, (y_top + arch_w / 2) * s, (x + arch_w) * s, y_bottom * s], fill=fill)
        draw.pieslice(
            [x * s, y_top * s, (x + arch_w) * s, (y_top + arch_w) * s],
            start=180,
            end=360,
            fill=fill,
        )
        # light pilaster on the right edge of each arch
        px = (x + arch_w + gap * 0.30) * s
        draw.rectangle([px, (y_top - 0.4) * s, px + max(1, gap * 0.38 * s), y_bottom * s], fill=highlight)
        x += arch_w + gap


def draw_tooth(img: Image.Image, cx: float, top: float, height: float, s: int,
               outline_width: float = 0.55) -> Image.Image:
    """Draw Milo (helmeted tooth) in cell coordinates on a scene image."""
    scale_t = height / 72.0

    def P(x: float, y: float):
        return (
            (cx + (x - 50) * scale_t) * s,
            (top + (y - 16) * scale_t) * s,
        )

    d = ImageDraw.Draw(img)
    pts = tooth_points(cx, top, height)
    d.polygon([(x * s, y * s) for x, y in pts], fill=IVORY)
    d.line([(x * s, y * s) for x, y in pts] + [(pts[0][0] * s, pts[0][1] * s)],
           fill=LINE, width=max(1, int(outline_width * s)), joint="curve")

    # Cheek guards (drawn first, behind the dome).
    for gx, ang in ((23.5, 9), (76.5, -9)):
        gw, gh = 9 * scale_t * s, 20 * scale_t * s
        g = Image.new("RGBA", (max(2, int(gw)), max(2, int(gh))), (0, 0, 0, 0))
        gd = ImageDraw.Draw(g)
        gd.rounded_rectangle([0, 0, g.width - 1, g.height - 1], radius=int(gw * 0.32), fill=GOLD + (255,))
        gd.rounded_rectangle([0, int(g.height * 0.55), g.width - 1, g.height - 1],
                             radius=int(gw * 0.32), fill=hx("#9A6B3A") + (255,))
        g = g.rotate(-ang, expand=True, resample=Image.BICUBIC)
        px, py = P(gx, 37)
        img.paste(g, (int(px - g.width / 2), int(py - g.height / 2)), g)
    d = ImageDraw.Draw(img)

    # Fan-shaped red crest.
    for angle, dx, hh, color in ((-24, -2.6, 11.0, CREST_DARK), (24, 2.6, 11.0, CREST_DARK),
                                 (0, 0.0, 13.5, CREST)):
        cw = 3.0 * scale_t * s
        ch = hh * scale_t * s
        crest_img = Image.new("RGBA", (max(2, int(cw)) + 2, max(2, int(ch)) + 2), (0, 0, 0, 0))
        cd = ImageDraw.Draw(crest_img)
        cd.rounded_rectangle([0, 0, cw, ch], radius=cw / 2, fill=color + (255,))
        crest_img = crest_img.rotate(-angle, expand=True, resample=Image.BICUBIC)
        px, py = P(50 + dx, 5.5)
        img.paste(crest_img, (int(px - crest_img.width / 2), int(py - crest_img.height / 2)), crest_img)
    d = ImageDraw.Draw(img)

    # Gilded dome with highlight and shade.
    dx, dy = P(50, 24)
    dome_w, dome_h = 56 * scale_t * s, 27 * scale_t * s
    d.ellipse([dx - dome_w / 2, dy - dome_h / 2, dx + dome_w / 2, dy + dome_h / 2], fill=GOLD)
    d.ellipse([dx - dome_w * 0.33, dy - dome_h * 0.36, dx + dome_w * 0.18, dy - dome_h * 0.02],
              fill=GOLD_LIGHT)
    d.ellipse([dx - dome_w / 2, dy + dome_h * 0.20, dx + dome_w / 2, dy + dome_h / 2], fill=hx("#9A6B3A"))
    d.ellipse([dx - dome_w / 2, dy - dome_h / 2, dx + dome_w / 2, dy + dome_h / 2],
              outline=hx("#6E4A26"), width=max(1, int(0.6 * s)))

    # Brow band with three rivets.
    bx, by = P(50, 34)
    band_w, band_h = 66 * scale_t * s, 6 * scale_t * s
    d.rounded_rectangle([bx - band_w / 2, by - band_h / 2, bx + band_w / 2, by + band_h / 2],
                        radius=band_h / 2, fill=hx("#6E4A26"))
    for rx in (-22, 0, 22):
        px = bx + rx * scale_t * s
        rr = 1.9 * scale_t * s
        d.ellipse([px - rr, by - rr, px + rr, by + rr], fill=GOLD_LIGHT)

    # Eyes with a white sparkle.
    for ex in (38.5, 61.5):
        px, py = P(ex, 46)
        rx, ry = 6.4 * scale_t * s, 7.6 * scale_t * s
        d.ellipse([px - rx, py - ry, px + rx, py + ry], fill=INK)
        sr = 2.1 * scale_t * s
        d.ellipse([px - rx * 0.45 - sr, py - ry * 0.45 - sr, px - rx * 0.45 + sr, py - ry * 0.45 + sr],
                  fill=(255, 255, 255))

    # Cheeks.
    for chx in (30, 70):
        px, py = P(chx, 54)
        rw, rh = 7.2 * scale_t * s, 5.2 * scale_t * s
        d.ellipse([px - rw, py - rh, px + rw, py + rh], fill=PINK)

    # Smile.
    smile = bezier((38, 56), (43, 66), (57, 66), (62, 56), steps=30)
    d.line([P(x, y) for x, y in smile], fill=INK, width=max(1, int(1.1 * s)), joint="curve")
    for x, y in (smile[0], smile[-1]):
        px, py = P(x, y)
        rr = 0.6 * s
        d.ellipse([px - rr, py - rr, px + rr, py + rr], fill=INK)
    return img


# ---------------------------------------------------------------------------
# Frieze (session reveal): 160 x 40 tesserae, 4:1, 1280 x 320 px
# ---------------------------------------------------------------------------

def draw_frieze_scene() -> Image.Image:
    cols, rows, scale = 160, 40, 4
    w, h = cols * scale, rows * scale
    img = gradient_rows(w, h, SKY_TOP, SKY_BOTTOM)
    s = scale
    d = ImageDraw.Draw(img)

    # Arena floor.
    floor_top = 34.0
    d.rectangle([0, floor_top * s, w, h], fill=FLOOR)
    d.rectangle([0, floor_top * s, w, (floor_top + 0.45) * s], fill=FLOOR_DARK)
    # A few lighter sand tiles.
    for i in range(0, cols, 9):
        d.rectangle([(i + 3) * s, (floor_top + 1.6) * s, (i + 6) * s, (floor_top + 2.0) * s],
                    fill=hx("#E2C292"))

    # Colosseum walls on both sides.
    def colosseum(x0: float, x1: float):
        d = ImageDraw.Draw(img)
        d.rectangle([x0 * s, 15.5 * s, x1 * s, 35.5 * s], fill=TERRA)
        d.rectangle([x0 * s, 13.8 * s, x1 * s, 15.5 * s], fill=TERRA_DARK)
        # Gold metope dots on the attic band.
        for i in range(4):
            gx = x0 + 4 + i * ((x1 - x0 - 8) / 3.5)
            d.rectangle([gx * s, 14.3 * s, (gx + 2.2) * s, 15.0 * s], fill=GOLD)
        # Tier 1 arches.
        draw_arches(d, x0 + 2.0, x1 - 3.0, 17.3, 24.6, 7.0, 4.0, s,
                    fill=OPENING, body=TERRA, highlight=TERRA_LIGHT)
        d.rectangle([x0 * s, 25.4 * s, x1 * s, 26.6 * s], fill=TERRA_DARK)
        # Tier 2 arches.
        draw_arches(d, x0 + 2.0, x1 - 3.0, 28.0, 35.2, 7.0, 4.0, s,
                    fill=OPENING, body=TERRA, highlight=TERRA_LIGHT)
        # Base.
        d.rectangle([x0 * s, 35.2 * s, x1 * s, 36.2 * s], fill=TERRA_DARK)

    colosseum(5.0, 62.0)
    colosseum(98.0, 155.0)

    # Milo in the centre, wearing his helmet, standing in the arena.
    img = draw_tooth(img, cx=80.0, top=10.6, height=27.5, s=s)

    # Soft sun disc high above the floor? Keep the sky calm: a small gold sun
    # on the left and a green laurel sprig on the right.
    d = ImageDraw.Draw(img)
    sx, sy, sr = 16.0, 7.5, 2.7
    d.ellipse([(sx - sr) * s, (sy - sr) * s, (sx + sr) * s, (sy + sr) * s], fill=GOLD_LIGHT)
    d.ellipse([(sx - sr * 0.55) * s, (sy - sr * 0.55) * s, (sx + sr * 0.55) * s, (sy + sr * 0.55) * s], fill=GOLD)
    for i in range(5):
        angle = -150 + i * 30
        rad = math.radians(angle)
        x0 = sx + math.cos(rad) * sr * 1.35
        y0 = sy + math.sin(rad) * sr * 1.35
        x1 = sx + math.cos(rad) * sr * 1.95
        y1 = sy + math.sin(rad) * sr * 1.95
        d.line([x0 * s, y0 * s, x1 * s, y1 * s], fill=GOLD, width=max(1, int(0.8 * s)))
    # laurel sprig on the right
    for i in range(5):
        lx = 139.0 + i * 2.6
        ly = 8.0 + i * 1.6
        leaf = Image.new("RGBA", (int(4.2 * s), int(2.0 * s)), (0, 0, 0, 0))
        ld = ImageDraw.Draw(leaf)
        ld.ellipse([0, 0, 4.2 * s, 2.0 * s], fill=(LAUREL if i % 2 == 0 else LAUREL_DARK) + (255,))
        leaf = leaf.rotate(-35, expand=True, resample=Image.BICUBIC)
        img.paste(leaf, (int(lx * s - leaf.width / 2), int(ly * s - leaf.height / 2)), leaf)

    draw_border(img, s, outer=1, inner=1)
    return img


# ---------------------------------------------------------------------------
# Arena backdrop (workshop): 100 x 100 tesserae, 1000 x 1000 px
# ---------------------------------------------------------------------------

def draw_arena_scene() -> Image.Image:
    cols, rows, scale = 100, 100, 4
    w, h = cols * scale, rows * scale
    img = gradient_rows(w, h, SKY_TOP, SKY_BOTTOM)
    s = scale
    d = ImageDraw.Draw(img)

    # Sun and two little birds in the sky.
    sx, sy, sr = 15.0, 14.0, 3.6
    d.ellipse([(sx - sr) * s, (sy - sr) * s, (sx + sr) * s, (sy + sr) * s], fill=GOLD_LIGHT)
    d.ellipse([(sx - sr * 0.55) * s, (sy - sr * 0.55) * s, (sx + sr * 0.55) * s, (sy + sr * 0.55) * s], fill=GOLD)
    for bx, by in ((62, 12), (72, 16), (55, 20)):
        d.arc([(bx - 2.4) * s, (by - 1.4) * s, bx * s, (by + 1.4) * s], start=200, end=340,
              fill=hx("#5C4632"), width=max(1, int(0.7 * s)))
        d.arc([bx * s, (by - 1.4) * s, (bx + 2.4) * s, (by + 1.4) * s], start=200, end=340,
              fill=hx("#5C4632"), width=max(1, int(0.7 * s)))

    # Arena floor.
    floor_top = 72.0
    d.rectangle([0, floor_top * s, w, h], fill=FLOOR)
    d.rectangle([0, floor_top * s, w, (floor_top + 0.7) * s], fill=FLOOR_DARK)
    # Concentric sand rings.
    for i, color in enumerate((hx("#CDA16C"), hx("#D9B382"), hx("#C89A64"), hx("#D9B382"))):
        pad_x = 9 + i * 8.5
        pad_y = 1.2 + i * 2.0
        cy = 93.0
        d.ellipse([pad_x * s, (cy - pad_y) * s, (100 - pad_x) * s, (cy + pad_y) * s],
                  outline=color, width=max(1, int(0.9 * s)))

    # Colosseum / amphitheatre wall with two tiers of arches.
    wall_top, wall_bottom = 38.0, 72.0
    d.rectangle([5 * s, wall_top * s, 95 * s, wall_bottom * s], fill=TERRA)
    d.rectangle([5 * s, (wall_top - 2.0) * s, 95 * s, wall_top * s], fill=TERRA_DARK)
    # Decorative metopes in the attic band.
    for i in range(8):
        gx = 9 + i * 10.5
        d.rectangle([gx * s, (wall_top - 1.5) * s, (gx + 4.0) * s, (wall_top - 0.7) * s], fill=GOLD)
    d.rectangle([5 * s, 50.4 * s, 95 * s, 52.6 * s], fill=TERRA_DARK)
    d.rectangle([8.5 * s, 50.9 * s, 91.5 * s, 51.3 * s], fill=GOLD)
    # Tier 1.
    draw_arches(d, 9.0, 92.0, 41.0, 49.6, 6.0, 5.4, s,
                fill=OPENING, body=TERRA, highlight=TERRA_LIGHT)
    # Tier 2.
    draw_arches(d, 9.0, 92.0, 54.8, 69.6, 6.0, 5.4, s,
                fill=OPENING, body=TERRA, highlight=TERRA_LIGHT)
    # Base.
    d.rectangle([5 * s, 69.6 * s, 95 * s, 72.0 * s], fill=TERRA_DARK)
    d.rectangle([6 * s, 70.3 * s, 94 * s, 70.8 * s], fill=hx("#9A6B3A"))

    # Green laurel sprigs in the upper corners.
    for side in (0, 1):
        for i in range(6):
            lx = 10.0 + i * 2.4 if side == 0 else 90.0 - i * 2.4
            ly = 22.0 + i * 2.2
            leaf = Image.new("RGBA", (int(4.6 * s), int(2.2 * s)), (0, 0, 0, 0))
            ld = ImageDraw.Draw(leaf)
            ld.ellipse([0, 0, 4.6 * s, 2.2 * s], fill=(LAUREL if i % 2 == 0 else LAUREL_DARK) + (255,))
            leaf = leaf.rotate(32 if side == 0 else -32, expand=True, resample=Image.BICUBIC)
            img.paste(leaf, (int(lx * s - leaf.width / 2), int(ly * s - leaf.height / 2)), leaf)

    draw_border(img, s, outer=2, inner=2)
    return img


# ---------------------------------------------------------------------------
# Output
# ---------------------------------------------------------------------------

def write_imageset(name: str, filename: str, image: Image.Image) -> None:
    folder = ASSETS / f"{name}.imageset"
    folder.mkdir(parents=True, exist_ok=True)
    path = folder / filename
    image.save(path, "PNG", optimize=True)
    contents = f"""{{
  "images" : [
    {{
      "filename" : "{filename}",
      "idiom" : "universal"
    }}
  ],
  "info" : {{
    "author" : "xcode",
    "version" : 1
  }}
}}
"""
    (folder / "Contents.json").write_text(contents)
    print(f"Wrote {path} ({image.size[0]}x{image.size[1]}, {path.stat().st_size // 1024} KB)")


def main() -> None:
    # Frieze: 160 x 40 tesserae of 8 px -> 1280 x 320 (4:1)
    frieze_scene = draw_frieze_scene()
    frieze = render_tesserae(frieze_scene, cols=160, rows=40, cell=8, grout=1, seed=11)
    write_imageset("MosaicFrieze", "mosaic-frieze.png", frieze)

    # Arena: 100 x 100 tesserae of 10 px -> 1000 x 1000 (1:1)
    arena_scene = draw_arena_scene()
    arena = render_tesserae(arena_scene, cols=100, rows=100, cell=10, grout=1, seed=23)
    write_imageset("MosaicArena", "mosaic-arena.png", arena)


if __name__ == "__main__":
    main()
