#!/usr/bin/env python3
"""Generate the procedural Roman mosaic images for ToothBrushHero.

  - MosaicPiece-<motif>: six small pictures, one revealed per gate during a
                  session (24 x 24 tesserae -> 240 x 240 px each; see MosaicMotif)
  - MosaicArena:  square arena backdrop for the "Mosaik-Werkstatt"
                  (100 x 100 tesserae -> 1000 x 1000 px)
  - PuzzleHelmet: the helmet motif again for the tile puzzle, at 40 px per
                  tessera (24 x 24 tesserae -> 960 x 960 px) so the 4/6/8 grids
                  stay sharp (the 240 px frieze piece would be upscaled 4x)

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


# ---------------------------------------------------------------------------
# Motif pieces (session reveal): one 24 x 24 tesserae picture per gate (#39)
# ---------------------------------------------------------------------------
# Each piece must read on its own at about 48 pt, so the silhouettes are bold
# and high-contrast on a light ground. Coordinates are in tesserae units
# (0...24); the scene is drawn at MOTIF_SCALE pixels per tessera and then
# rendered as tesserae. The story order and the gate -> motif mapping live in
# BrushCore/Sources/BrushCore/MosaicMotif.swift; keep the names in sync.

MOTIF_COLS = 24
MOTIF_SCALE = 8
GOLD_DARK = hx("#B8832A")


def new_motif_canvas() -> tuple[Image.Image, ImageDraw.ImageDraw]:
    size = MOTIF_COLS * MOTIF_SCALE
    img = gradient_rows(size, size, SKY_TOP, SKY_BOTTOM)
    return img, ImageDraw.Draw(img)


def finish_motif(img: Image.Image) -> Image.Image:
    draw_border(img, MOTIF_SCALE, outer=1, inner=1)
    return img


def poly(d: ImageDraw.ImageDraw, points, fill) -> None:
    d.polygon([(x * MOTIF_SCALE, y * MOTIF_SCALE) for x, y in points], fill=fill)


def oval(d: ImageDraw.ImageDraw, x0, y0, x1, y1, fill=None, outline=None, width=1) -> None:
    s = MOTIF_SCALE
    d.ellipse([x0 * s, y0 * s, x1 * s, y1 * s], fill=fill, outline=outline, width=int(width * s))


def rect(d: ImageDraw.ImageDraw, x0, y0, x1, y1, fill) -> None:
    s = MOTIF_SCALE
    d.rectangle([x0 * s, y0 * s, x1 * s, y1 * s], fill=fill)


def draw_motif_laurel() -> Image.Image:
    """Laurel wreath with a red ribbon."""
    img, d = new_motif_canvas()
    cx, cy, radius = 12.0, 11.5, 6.6
    for i in range(18):
        angle = math.radians(i * 20 + 100)
        x = cx + radius * math.cos(angle)
        y = cy + radius * math.sin(angle)
        color = LAUREL if i % 2 == 0 else LAUREL_DARK
        oval(d, x - 1.9, y - 1.2, x + 1.9, y + 1.2, fill=color)
    oval(d, cx - 4.8, cy - 4.8, cx + 4.8, cy + 4.8, outline=LAUREL_DARK, width=0.6)
    for i in range(3):
        angle = math.radians(300 + i * 30)
        x = cx + radius * math.cos(angle)
        y = cy + radius * math.sin(angle)
        oval(d, x - 0.8, y - 0.8, x + 0.8, y + 0.8, fill=CREST)
    poly(d, [(12, 18.2), (7.6, 21.6), (9.6, 18.0)], CREST)
    poly(d, [(12, 18.2), (16.4, 21.6), (14.4, 18.0)], CREST)
    oval(d, 10.9, 17.2, 13.1, 19.4, fill=CREST_DARK)
    return finish_motif(img)


def draw_motif_helmet() -> Image.Image:
    """Roman legionary helmet with a red crest."""
    img, d = new_motif_canvas()
    poly(d, [(7.0, 10.0), (8.0, 4.6), (12.0, 3.2), (16.0, 4.6), (17.0, 10.0)], CREST)
    d.pieslice([6 * MOTIF_SCALE, 6 * MOTIF_SCALE, 18 * MOTIF_SCALE, 20 * MOTIF_SCALE],
               180, 360, fill=GOLD)
    rect(d, 5.2, 12.6, 18.8, 14.8, GOLD_DARK)
    poly(d, [(6.2, 14.8), (9.4, 14.8), (9.0, 20.4), (6.8, 20.4)], GOLD)
    poly(d, [(17.8, 14.8), (14.6, 14.8), (15.0, 20.4), (17.2, 20.4)], GOLD)
    rect(d, 9.4, 15.0, 14.6, 16.4, INK)
    oval(d, 9.0, 7.0, 11.4, 9.4, fill=GOLD_LIGHT)
    return finish_motif(img)


def draw_motif_eagle() -> Image.Image:
    """Golden Roman eagle (aquila) on a dark medallion."""
    img, d = new_motif_canvas()
    oval(d, 2.2, 2.2, 21.8, 21.8, fill=OUTER)
    oval(d, 3.0, 3.0, 21.0, 21.0, outline=GOLD, width=0.6)
    left = [(11.0, 9.4), (3.6, 5.6), (3.0, 9.0), (5.0, 10.2), (4.2, 13.4), (7.0, 13.6), (6.8, 16.0),
            (10.8, 16.0)]
    poly(d, left, GOLD_LIGHT)
    poly(d, [(24 - x, y) for x, y in left], GOLD_LIGHT)
    poly(d, [(10.0, 17.6), (14.0, 17.6), (12.0, 21.2)], GOLD)
    oval(d, 9.4, 8.0, 14.6, 18.4, fill=GOLD)
    oval(d, 10.2, 4.6, 13.8, 8.6, fill=GOLD_LIGHT)
    poly(d, [(12.0, 6.2), (15.4, 7.0), (12.2, 8.4)], TERRA_LIGHT)
    oval(d, 11.5, 5.5, 12.5, 6.5, fill=INK)
    return finish_motif(img)

def draw_motif_shield() -> Image.Image:
    """Roman scutum with a gold boss, in front of a sword."""
    img, d = new_motif_canvas()
    rect(d, 11.1, 1.8, 12.9, 18.0, SKY_BOTTOM)
    poly(d, [(11.1, 1.8), (12.9, 1.8), (12.0, 0.8)], INK)
    rect(d, 11.1, 2.0, 12.9, 17.6, LINE)
    rect(d, 8.4, 17.6, 15.6, 19.2, GOLD_DARK)
    rect(d, 11.0, 19.2, 13.0, 22.0, INK)
    oval(d, 6.2, 3.2, 17.8, 21.4, fill=GOLD)
    oval(d, 7.0, 4.0, 17.0, 20.6, fill=CREST)
    rect(d, 6.2, 8.0, 17.8, 16.8, CREST)
    oval(d, 6.2, 3.2, 17.8, 8.4, fill=None)
    rect(d, 11.2, 4.0, 12.8, 20.4, GOLD)
    oval(d, 9.2, 9.4, 14.8, 15.0, fill=GOLD)
    oval(d, 10.2, 10.4, 13.8, 14.0, fill=GOLD_LIGHT)
    return finish_motif(img)

def draw_motif_amphora() -> Image.Image:
    """Terracotta amphora with a gold band and two handles."""
    img, d = new_motif_canvas()
    for sign in (-1, 1):
        cx = 12 + sign * 5.2
        d.arc([(cx - 2.4) * MOTIF_SCALE, 5.6 * MOTIF_SCALE, (cx + 2.4) * MOTIF_SCALE, 14.0 * MOTIF_SCALE],
              90 if sign < 0 else 270, 270 if sign < 0 else 450,
              fill=TERRA_DARK, width=int(1.2 * MOTIF_SCALE))
    rect(d, 10.0, 4.6, 14.0, 9.4, TERRA)
    oval(d, 6.8, 7.6, 17.2, 21.0, fill=TERRA)
    oval(d, 8.8, 3.2, 15.2, 5.6, fill=TERRA_DARK)
    poly(d, [(7.4, 11.8), (16.6, 11.8), (16.9, 13.6), (7.1, 13.6)], GOLD)
    poly(d, [(8.4, 16.4), (15.6, 16.4), (14.6, 18.4), (9.4, 18.4)], GOLD_DARK)
    oval(d, 8.6, 9.0, 10.2, 12.0, fill=TERRA_LIGHT)
    rect(d, 9.0, 20.4, 15.0, 21.6, FLOOR_DARK)
    return finish_motif(img)


def draw_motif_colosseum() -> Image.Image:
    """The Colosseum under a golden sun (the grand finale)."""
    img, d = new_motif_canvas()
    oval(d, 15.8, 2.4, 21.2, 7.8, fill=GOLD)
    oval(d, 16.8, 3.4, 20.2, 6.8, fill=GOLD_LIGHT)
    poly(d, [(2.2, 20.6), (3.4, 7.6), (20.6, 7.6), (21.8, 20.6)], FLOOR_DARK)
    rect(d, 2.8, 6.2, 21.2, 8.2, TERRA_DARK)
    for row_top, row_bottom in ((9.6, 13.2), (15.0, 20.2)):
        for i in range(4):
            x = 4.6 + i * 4.2
            d.pieslice([x * MOTIF_SCALE, row_top * MOTIF_SCALE, (x + 2.8) * MOTIF_SCALE,
                        (row_top + 2.8) * MOTIF_SCALE], 180, 360, fill=OPENING)
            rect(d, x, row_top + 1.4, x + 2.8, row_bottom, OPENING)
    rect(d, 2.0, 20.2, 22.0, 21.6, TERRA_DARK)
    return finish_motif(img)

MOTIFS = {
    "laurel": draw_motif_laurel,
    "helmet": draw_motif_helmet,
    "eagle": draw_motif_eagle,
    "shield": draw_motif_shield,
    "amphora": draw_motif_amphora,
    "colosseum": draw_motif_colosseum,
}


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
    # Motif pieces: 24 x 24 tesserae of 10 px -> 240 x 240 (1:1), one per gate
    for index, (name, draw_scene) in enumerate(MOTIFS.items()):
        piece = render_tesserae(draw_scene(), cols=MOTIF_COLS, rows=MOTIF_COLS, cell=10, grout=1, seed=40 + index)
        write_imageset(f"MosaicPiece-{name}", f"mosaic-piece-{name}.png", piece)

    # Arena: 100 x 100 tesserae of 10 px -> 1000 x 1000 (1:1)
    arena_scene = draw_arena_scene()
    arena = render_tesserae(arena_scene, cols=100, rows=100, cell=10, grout=1, seed=23)
    write_imageset("MosaicArena", "mosaic-arena.png", arena)

    # Puzzle helmet: same scene and colour seed as MosaicPiece-helmet (index 1
    # -> seed 41), 40 px tesserae -> 960 x 960; 960 divides by 4, 6 and 8.
    helmet = render_tesserae(draw_motif_helmet(), cols=MOTIF_COLS, rows=MOTIF_COLS, cell=40, grout=5, seed=41)
    write_imageset("PuzzleHelmet", "puzzle-helmet.png", helmet)


if __name__ == "__main__":
    main()
