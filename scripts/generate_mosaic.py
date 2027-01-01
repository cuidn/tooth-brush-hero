#!/usr/bin/env python3
"""Generate the procedural Roman mosaic images for ToothBrushHero.

  - MosaicPiece-<motif>: six small pictures, one revealed per gate during a
                  session (24 x 24 tesserae -> 240 x 240 px each; see MosaicMotif)
  - MosaicArena:  square arena backdrop for the "Mosaik-Werkstatt"
                  (100 x 100 tesserae -> 1000 x 1000 px)
  - PuzzleHelmet: a dedicated, busier helmet picture for the tile puzzle
                  (96 x 96 tesserae -> 960 x 960 px) in the arena's Roman
                  palette: a centurion helmet on a glowing disc in a laurel wreath, fine detail so tiles
                  are easy to tell apart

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
# Puzzle picture: centurion helmet, 96 x 96 tesserae, 960 x 960 px
# ---------------------------------------------------------------------------
# Same Roman palette and style as the arena backdrop, but made for the tile
# puzzle: a big centurion helmet (drawn after a replica: red crescent crest on
# a steel holder, visor, brass band with rivets, ear guard, cheek plates and
# neck guard) on a glowing disc inside a laurel wreath, on a maroon lattice
# with a different ornament in each corner, so the tiles differ from each other
# even on the 8 x 8 grid. 96 divides by 4, 6 and
# 8: a 6 x 6 tile holds 16 x 16 tesserae and an 8 x 8 tile 12 x 12.

PUZZLE_COLS = 96   # tesserae per side
PUZZLE_UNITS = 48  # the scene is drawn in 48 units; one unit is two tesserae
# Warm polished steel for the helmet (brass details reuse GOLD*).
STEEL_LIGHT = hx("#F7F2E4")
STEEL = hx("#D9D1BE")
STEEL_DARK = hx("#9A917E")
STEEL_SHADOW = hx("#746B5B")


def chaikin(points, rounds=2, closed=True):
    """Round a polygon's corners (Chaikin corner cutting)."""
    pts = list(points)
    for _ in range(rounds):
        out = []
        count = len(pts)
        for i in range(count if closed else count - 1):
            (x0, y0), (x1, y1) = pts[i], pts[(i + 1) % count]
            out.append((0.75 * x0 + 0.25 * x1, 0.75 * y0 + 0.25 * y1))
            out.append((0.25 * x0 + 0.75 * x1, 0.25 * y0 + 0.75 * y1))
        pts = out if closed else [pts[0]] + out + [pts[-1]]
    return pts


def draw_puzzle_helmet_scene() -> Image.Image:
    s = 16  # canvas pixels per unit: 768 px, i.e. 8 px per tessera
    size = PUZZLE_UNITS * s
    img = Image.new("RGB", (size, size), OPENING)
    d = ImageDraw.Draw(img)
    edge = max(1, int(0.5 * s))  # about one tessera

    def P(points):
        return [(x * s, y * s) for x, y in points]

    def R(x0, y0, x1, y1, fill):
        d.rectangle([x0 * s, y0 * s, x1 * s, y1 * s], fill=fill)

    def E(x0, y0, x1, y1, fill=None, outline=None, width=0.0):
        d.ellipse([x0 * s, y0 * s, x1 * s, y1 * s], fill=fill, outline=outline, width=int(width * s))

    # Deep maroon field with a diamond lattice.
    lattice = hx("#84392A")
    for k in range(-48, 96, 6):
        d.line(P([(k, 0), (k + 48, 48)]), fill=lattice, width=int(0.9 * s))
        d.line(P([(k, 48), (k + 48, 0)]), fill=lattice, width=int(0.9 * s))

    # A different gold or ivory ornament in each corner.
    def ornament(cx_, cy_, kind):
        if kind == 0:      # sun
            E(cx_ - 2.6, cy_ - 2.6, cx_ + 2.6, cy_ + 2.6, fill=GOLD_LIGHT)
            E(cx_ - 1.5, cy_ - 1.5, cx_ + 1.5, cy_ + 1.5, fill=GOLD)
        elif kind == 1:    # laurel sprig
            for i in range(3):
                leaf = Image.new("RGBA", (int(3.2 * s), int(1.6 * s)), (0, 0, 0, 0))
                ImageDraw.Draw(leaf).ellipse([0, 0, 3.2 * s, 1.6 * s], fill=(LAUREL if i % 2 == 0 else LAUREL_DARK) + (255,))
                leaf = leaf.rotate(-40 + i * 30, expand=True, resample=Image.BICUBIC)
                img.paste(leaf, (int((cx_ - 1.6 + i * 1.5) * s - leaf.width / 2), int((cy_ + 1.2 - i * 1.5) * s - leaf.height / 2)), leaf)
        elif kind == 2:    # diamond
            d.polygon(P([(cx_, cy_ - 3.0), (cx_ + 2.4, cy_), (cx_, cy_ + 3.0), (cx_ - 2.4, cy_)]), fill=GOLD)
            d.polygon(P([(cx_, cy_ - 1.6), (cx_ + 1.2, cy_), (cx_, cy_ + 1.6), (cx_ - 1.2, cy_)]), fill=TERRA)
        else:              # four-point star
            d.polygon(P([(cx_, cy_ - 3.0), (cx_ + 0.9, cy_ - 0.9), (cx_ + 3.0, cy_), (cx_ + 0.9, cy_ + 0.9),
                         (cx_, cy_ + 3.0), (cx_ - 0.9, cy_ + 0.9), (cx_ - 3.0, cy_), (cx_ - 0.9, cy_ - 0.9)]), fill=IVORY)

    for kind, (ox, oy) in enumerate(((4.6, 4.6), (43.4, 4.6), (4.6, 43.4), (43.4, 43.4))):
        ornament(ox, oy, kind)

    # Small studs scattered irregularly over the field so edge tiles differ.
    stud_rng = random.Random(7)
    studs = 0
    while studs < 26:
        sx, sy = stud_rng.uniform(1.5, 46.5), stud_rng.uniform(1.5, 46.5)
        if math.hypot(sx - 24.0, sy - 24.0) < 24.4 or any(math.hypot(sx - ox, sy - oy) < 5.0 for ox, oy in ((4.6, 4.6), (43.4, 4.6), (4.6, 43.4), (43.4, 43.4))):
            continue
        colour = (GOLD, IVORY, TERRA_LIGHT, GOLD_LIGHT)[studs % 4]
        d.polygon(P([(sx, sy - 1.0), (sx + 0.8, sy), (sx, sy + 1.0), (sx - 0.8, sy)]), fill=colour)
        studs += 1

    # Sunburst disc behind the helmet: dark rim, gold band, warm gold rays.
    centre = (24.0, 24.0)
    E(2.0, 2.0, 46.0, 46.0, fill=OUTER)
    E(2.9, 2.9, 45.1, 45.1, fill=GOLD)
    E(3.9, 3.9, 44.1, 44.1, fill=GOLD_DARK)
    E(4.4, 4.4, 43.6, 43.6, fill=hx("#6E2E22"))
    rays = Image.new("RGBA", img.size, (0, 0, 0, 0))
    rd = ImageDraw.Draw(rays)
    for i in range(16):
        a0 = math.radians(i * 22.5)
        a1 = math.radians(i * 22.5 + 11.25)
        rd.polygon(P([centre, (24 + 40 * math.cos(a0), 24 + 40 * math.sin(a0)),
                      (24 + 40 * math.cos(a1), 24 + 40 * math.sin(a1))]), fill=hx("#7A3326") + (255,))
    disc_mask = Image.new("L", img.size, 0)
    ImageDraw.Draw(disc_mask).ellipse([4.4 * s, 4.4 * s, 43.6 * s, 43.6 * s], fill=255)
    img.paste(rays, (0, 0), Image.composite(rays.getchannel("A"), Image.new("L", img.size, 0), disc_mask))

    # Warm glow behind the helmet (stepped rings read as mosaic banding).
    for radius, colour in ((18.0, "#86542E"), (15.0, "#9C6534"), (12.0, "#B57A3C")):
        E(24.0 - radius, 24.0 - radius, 24.0 + radius, 24.0 + radius, fill=hx(colour))

    # Laurel wreath around the inside of the disc, with a few red berries.
    for i in range(32):
        ang = math.radians(i * 11.25)
        ring = 19.4 + (0.55 if i % 2 == 0 else -0.55)
        lx, ly = 24 + ring * math.cos(ang), 24 + ring * math.sin(ang)
        leaf = Image.new("RGBA", (int(3.8 * s), int(1.9 * s)), (0, 0, 0, 0))
        ImageDraw.Draw(leaf).ellipse([0, 0, 3.8 * s, 1.9 * s], fill=(LAUREL if i % 2 == 0 else LAUREL_DARK) + (255,))
        leaf = leaf.rotate(-math.degrees(ang) + 90 + (18 if i % 2 == 0 else -18), expand=True, resample=Image.BICUBIC)
        img.paste(leaf, (int(lx * s - leaf.width / 2), int(ly * s - leaf.height / 2)), leaf)
    for i in range(0, 32, 4):
        ang = math.radians(i * 11.25 + 5.6)
        bx, by = 24 + 19.4 * math.cos(ang), 24 + 19.4 * math.sin(ang)
        E(bx - 0.7, by - 0.7, bx + 0.7, by + 0.7, fill=CREST)

    # Roman centurion helmet facing left, in the proportions of the classic
    # replica: a narrow dome with brass swooshes, a flat brow visor, a wider
    # bowl with a brass band and two rivets, a brass ear guard, a wavy rear
    # plate, a scalloped front cheek plate, a flared neck guard and a big
    # crescent of red horsehair on a wide steel crest holder. Shapes are
    # written in a 1352 x 1520 sketch grid and mapped into the scene.
    K = 0.027

    def T(points):
        return [(24.0 + (x - 690) * K, 24.0 + (y - 750) * K) for x, y in points]

    def resample(points, n):
        lengths = [0.0]
        for (x0, y0), (x1, y1) in zip(points, points[1:]):
            lengths.append(lengths[-1] + math.hypot(x1 - x0, y1 - y0))
        out = []
        for i in range(n):
            target = lengths[-1] * i / (n - 1)
            j = max(k for k in range(len(lengths)) if lengths[k] <= target)
            j = min(j, len(points) - 2)
            span = lengths[j + 1] - lengths[j]
            f = (target - lengths[j]) / span if span else 0.0
            out.append((points[j][0] + (points[j + 1][0] - points[j][0]) * f,
                        points[j][1] + (points[j + 1][1] - points[j][1]) * f))
        return out

    def outline(points, width=None):
        d.line(P(points + [points[0]]), fill=OUTER, width=width or edge, joint="curve")

    def fill_gradient(points, stops):
        """Fill a polygon with a left-to-right metal gradient."""
        mask = Image.new("L", img.size, 0)
        ImageDraw.Draw(mask).polygon(P(points), fill=255)
        xs = [x for x, _ in points]
        x_min, x_max = min(xs), max(xs)
        grad = Image.new("RGB", img.size)
        gd = ImageDraw.Draw(grad)
        for px in range(img.size[0]):
            t = min(1.0, max(0.0, (px / s - x_min) / (x_max - x_min)))
            colour = stops[-1][1]
            for (t0, c0), (t1, c1) in zip(stops, stops[1:]):
                if t0 <= t <= t1:
                    f = (t - t0) / (t1 - t0) if t1 > t0 else 0.0
                    colour = tuple(round(c0[i] + (c1[i] - c0[i]) * f) for i in range(3))
                    break
            gd.line([(px, 0), (px, img.size[1])], fill=colour)
        img.paste(grad, (0, 0), mask)

    METAL = ((0.0, STEEL_LIGHT), (0.3, STEEL), (0.7, STEEL_DARK), (1.0, STEEL_SHADOW))

    def rivet(x, y, r=1.0):
        cx_, cy_ = T([(x, y)])[0]
        E(cx_ - r, cy_ - r, cx_ + r, cy_ + r, fill=OUTER)
        E(cx_ - r * 0.85, cy_ - r * 0.85, cx_ + r * 0.85, cy_ + r * 0.85, fill=GOLD_DARK)
        E(cx_ - r * 0.6, cy_ - r * 0.6, cx_ + r * 0.6, cy_ + r * 0.6, fill=GOLD)
        E(cx_ - r * 0.3, cy_ - r * 0.3, cx_ + r * 0.3, cy_ + r * 0.3, fill=GOLD_LIGHT)

    def brass_edge(points, width=0.5):
        """Brass rim with a dark outer edge, like the replica's plates."""
        d.line(P(points + [points[0]]), fill=OUTER, width=int((width + 0.6) * s), joint="curve")
        d.line(P(points + [points[0]]), fill=GOLD, width=int(width * s), joint="curve")
        d.line(P(points + [points[0]]), fill=GOLD_LIGHT, width=max(1, int(width * 0.3 * s)), joint="curve")

    # Horsehair plume: a crescent from a tip floating up-left, over the top,
    # down the right to the neck, with strands following the sweep.
    plume_outer = [(195, 295), (225, 225), (300, 160), (400, 110), (520, 75), (640, 62), (760, 85), (880, 140),
                   (980, 215), (1070, 310), (1140, 410), (1190, 520), (1215, 640), (1215, 770), (1190, 890),
                   (1140, 985), (1070, 1035), (1000, 1050)]
    holder_out = [(430, 375), (520, 345), (620, 310), (740, 295), (850, 320), (940, 380), (1005, 470), (1035, 580),
                  (1035, 700), (1005, 800), (955, 890), (905, 935)]
    holder_in = [(480, 440), (570, 400), (660, 385), (760, 385), (840, 410), (890, 470), (915, 560), (915, 650),
                 (895, 730), (865, 810), (840, 880)]
    O = T(resample(plume_outer, 48))
    I = T(resample(holder_out, 48))
    d.polygon(P(O + I[::-1]), fill=CREST)
    for frac, colour, w in ((0.16, CREST_DARK, 0.4), (0.38, CREST_DARK, 0.4), (0.6, TERRA_LIGHT, 0.4), (0.8, PINK, 0.4)):
        strand = [(o[0] * (1 - frac) + i[0] * frac, o[1] * (1 - frac) + i[1] * frac) for o, i in zip(O, I)]
        d.line(P(strand[2:-2]), fill=colour, width=int(w * s), joint="curve")
    d.line(P(O), fill=OUTER, width=edge, joint="curve")

    # Wide steel crest holder standing off the dome, with a strut and a tab.
    hold = T(holder_out) + T(holder_in)[::-1]
    d.polygon(P(hold), fill=STEEL)
    d.line(P(T(holder_out)), fill=STEEL_LIGHT, width=int(0.6 * s), joint="curve")
    d.line(P(T(holder_in)), fill=STEEL_DARK, width=int(0.7 * s), joint="curve")
    outline(hold)
    strut = T([(650, 560), (745, 405)])
    d.line(P(strut), fill=OUTER, width=int(1.7 * s))
    d.line(P(strut), fill=STEEL, width=int(0.9 * s))
    d.line(P(T([(775, 335), (770, 420)])), fill=OUTER, width=int(1.5 * s))
    d.line(P(T([(775, 335), (770, 420)])), fill=STEEL_LIGHT, width=int(0.8 * s))

    # Dark neck, then the flat neck guard flaring to the right.
    neck = chaikin(T([(700, 950), (860, 915), (885, 1000), (870, 1095), (780, 1125), (720, 1085)]))
    d.polygon(P(neck), fill=STEEL_SHADOW)
    outline(neck)
    guard = chaikin(T([(790, 1115), (880, 1085), (1000, 1090), (1080, 1160), (1130, 1235), (1118, 1257),
                       (1090, 1252), (1000, 1215), (900, 1190), (800, 1165)]), rounds=1)
    fill_gradient(guard, ((0.0, STEEL_SHADOW), (0.6, STEEL_DARK), (1.0, STEEL)))
    brass_edge(guard, 0.45)
    rivet(975, 1145, 1.0)

    # Rear cheek plate: dark steel with a wavy brass edge, behind the front one.
    rear = chaikin(T([(290, 990), (445, 1000), (452, 1090), (420, 1150), (405, 1230), (345, 1290), (335, 1345),
                      (330, 1400), (185, 1378), (165, 1345), (245, 1290), (255, 1235), (205, 1190), (215, 1130),
                      (255, 1080)]), rounds=1)
    d.polygon(P(rear), fill=hx("#8C8470"))
    d.line(P(T([(300, 1010), (430, 1020), (430, 1090)])), fill=STEEL_SHADOW, width=int(0.8 * s), joint="curve")
    brass_edge(rear, 0.6)

    # Dome and bowl: one body, narrow at the top, wider below the visor.
    body = chaikin(T([(300, 690), (320, 640), (365, 600), (430, 575), (510, 562), (600, 565), (680, 590),
                      (745, 635), (800, 690), (840, 760), (858, 850), (862, 925), (810, 965), (700, 975),
                      (195, 945), (190, 880), (205, 800), (230, 745)]), rounds=2)
    fill_gradient(body, METAL)
    E(*[v for pt in T([(330, 650), (520, 760)]) for v in pt], fill=STEEL_LIGHT)
    outline(body)

    # Brass swooshes on the dome top.
    sw_up = T([(310, 640), (400, 588), (500, 565), (590, 575), (670, 610), (740, 665), (755, 690)])
    sw_dn = T([(322, 700), (412, 652), (500, 632), (578, 648), (648, 686), (705, 728), (688, 712)])
    swoosh = sw_up + sw_dn[::-1]
    d.polygon(P(swoosh), fill=GOLD)
    d.line(P(sw_up), fill=GOLD_LIGHT, width=int(0.45 * s), joint="curve")
    d.line(P(sw_dn), fill=GOLD_DARK, width=int(0.4 * s), joint="curve")
    outline(swoosh, max(1, int(0.3 * s)))

    # Flat brow visor pointing left, with its rivet.
    visor = chaikin(T([(165, 690), (235, 676), (560, 676), (650, 690), (700, 752), (615, 762), (500, 748),
                       (235, 750), (170, 718)]), rounds=1)
    d.polygon(P(visor), fill=STEEL_LIGHT)
    d.line(P(T([(235, 748), (500, 746), (612, 760)])), fill=STEEL_SHADOW, width=int(0.6 * s), joint="curve")
    outline(visor)
    rivet(665, 732, 0.5)

    # Brass band sloping down to the right, and the two big rivets above it.
    band = T([(190, 875), (400, 895), (660, 925), (692, 935), (702, 975), (195, 945)])
    d.polygon(P(band), fill=GOLD)
    d.line(P(T([(192, 882), (400, 902), (662, 932)])), fill=GOLD_LIGHT, width=int(0.5 * s), joint="curve")
    d.line(P(T([(196, 938), (400, 950), (700, 970)])), fill=GOLD_DARK, width=int(0.5 * s), joint="curve")
    outline(band)
    rivet(487, 842, 1.4)
    rivet(605, 850, 1.35)

    # Brass ear guard arching from the band down the side of the neck.
    ear = T([(700, 935), (715, 880), (760, 850), (810, 880), (830, 960), (825, 1060), (810, 1140)])
    d.line(P(ear), fill=OUTER, width=int(1.7 * s), joint="curve")
    d.line(P(ear), fill=GOLD, width=int(1.0 * s), joint="curve")
    d.line(P(ear[1:-1]), fill=GOLD_LIGHT, width=int(0.3 * s), joint="curve")

    # Front cheek plate: bulbous, scalloped on the left, brass rim, three rivets.
    front = chaikin(T([(500, 1005), (580, 995), (700, 1040), (730, 1110), (745, 1200), (730, 1290), (690, 1350),
                       (620, 1400), (520, 1425), (420, 1408), (350, 1370), (325, 1335), (345, 1320), (385, 1290),
                       (395, 1240), (395, 1170), (385, 1110), (415, 1065), (455, 1030)]), rounds=1)
    fill_gradient(front, ((0.0, STEEL_DARK), (0.3, STEEL), (0.55, STEEL_LIGHT), (0.85, STEEL), (1.0, STEEL_DARK)))
    highlight = T([(470, 1060), (600, 1050), (640, 1200), (560, 1330), (470, 1260)])
    d.polygon(P(chaikin(highlight)), fill=STEEL_LIGHT)
    brass_edge(front, 0.8)
    rivet(480, 1140, 1.25)
    rivet(695, 1195, 1.25)
    rivet(415, 1365, 1.25)

    draw_border(img, s, outer=1, inner=1)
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

    # Puzzle helmet: a dedicated 96 x 96 tesserae picture (10 px tesserae ->
    # 960 x 960); both 960 and 96 divide by 4, 6 and 8.
    helmet = render_tesserae(draw_puzzle_helmet_scene(), cols=PUZZLE_COLS, rows=PUZZLE_COLS, cell=10, grout=1, seed=41)
    write_imageset("PuzzleHelmet", "puzzle-helmet.png", helmet)


if __name__ == "__main__":
    main()
