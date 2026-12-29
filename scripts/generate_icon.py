#!/usr/bin/env python3
"""Generate the 1024x1024 app icon for ToothBrushHero (Ancient Rome edition).

Only depends on Pillow. The design is drawn procedurally (no external assets):
terracotta background, a golden laurel wreath, and Milo the tooth wearing a
Roman legionary helmet.

Usage:
    python3 scripts/generate_icon.py
Output:
    ToothBrushHero/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png
"""

from __future__ import annotations

import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "ToothBrushHero/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"

SIZE = 1024
SS = 3  # supersampling factor for smooth edges


# --------------------------------------------------------------------------
# Colour helpers
# --------------------------------------------------------------------------

def hex_color(value: str) -> tuple[int, int, int]:
    value = value.lstrip("#")
    return tuple(int(value[i : i + 2], 16) for i in (0, 2, 4))  # type: ignore[return-value]


GOLD_LIGHT = hex_color("#F6D98A")
GOLD = hex_color("#E0A83D")
GOLD_DARK = hex_color("#A8762B")
BRONZE = hex_color("#9A6B3A")
BRONZE_DEEP = hex_color("#6E4A26")
IVORY = hex_color("#FFF7E0")
INK = hex_color("#2E241B")
TERRACOTTA_LIGHT = hex_color("#D9714F")
TERRACOTTA = hex_color("#B6402C")
TERRACOTTA_DEEP = hex_color("#7A2419")


def s(value: float) -> float:
    """Scale a coordinate from the 1024 design space to the supersampled canvas."""
    return value * SS


# --------------------------------------------------------------------------
# Geometry helpers
# --------------------------------------------------------------------------

def bezier(p0, p1, p2, p3, steps: int = 40):
    pts = []
    for i in range(steps + 1):
        t = i / steps
        mt = 1 - t
        x = mt**3 * p0[0] + 3 * mt**2 * t * p1[0] + 3 * mt * t**2 * p2[0] + t**3 * p3[0]
        y = mt**3 * p0[1] + 3 * mt**2 * t * p1[1] + 3 * mt * t**2 * p2[1] + t**3 * p3[1]
        pts.append((x, y))
    return pts


def tooth_points(scale: float, ox: float, oy: float):
    """Tooth silhouette in the same 100x100 coordinate system as the app."""
    segments = [
        ((50, 16), (62, 6), (84, 10), (84, 32)),
        ((84, 32), (84, 48), (78, 60), (76, 72)),
        ((76, 72), (74, 84), (68, 90), (62, 88)),
        ((62, 88), (56, 86), (54, 74), (50, 62)),
        ((50, 62), (46, 74), (44, 86), (38, 88)),
        ((38, 88), (32, 90), (26, 84), (24, 72)),
        ((24, 72), (22, 60), (16, 48), (16, 32)),
        ((16, 32), (16, 10), (38, 6), (50, 16)),
    ]
    pts = []
    for p0, p1, p2, p3 in segments:
        pts.extend(bezier(p0, p1, p2, p3, steps=48))
    return [(ox + x * scale, oy + y * scale) for x, y in pts]


def star_points(cx: float, cy: float, r: float, inner: float = 0.36, points: int = 4):
    pts = []
    for i in range(points * 2):
        angle = -math.pi / 2 + i * math.pi / points
        radius = r if i % 2 == 0 else r * inner
        pts.append((cx + math.cos(angle) * radius, cy + math.sin(angle) * radius))
    return pts


def leaf_polygon(cx: float, cy: float, radius: float, angle_deg: float, length: float, width: float):
    """An elliptical laurel leaf tangent to a circle around (cx, cy)."""
    theta = math.radians(angle_deg)
    center_x = cx + radius * math.cos(theta)
    center_y = cy + radius * math.sin(theta)
    # Tangent (direction along the wreath) and radial (outwards) unit vectors.
    tx, ty = -math.sin(theta), math.cos(theta)
    rx, ry = math.cos(theta), math.sin(theta)
    a = length / 2
    b = width / 2
    pts = []
    steps = 28
    for i in range(steps):
        t = 2 * math.pi * i / steps
        u = a * math.cos(t)
        v = b * math.sin(t)
        pts.append(
            (
                center_x + u * tx + v * rx,
                center_y + u * ty + v * ry,
            )
        )
    vein_end_a = (center_x - a * 0.82 * tx, center_y - a * 0.82 * ty)
    vein_end_b = (center_x + a * 0.82 * tx, center_y + a * 0.82 * ty)
    return pts, vein_end_a, vein_end_b


def paste_rotated_rect(layer, cx, cy, w, h, radius, angle, color):
    """Paste a rounded rectangle rotated by `angle` degrees around (cx, cy)."""
    rect = Image.new("RGBA", (int(w) + 2, int(h) + 2), (0, 0, 0, 0))
    rd = ImageDraw.Draw(rect)
    rd.rounded_rectangle([0, 0, w, h], radius=radius, fill=color)
    rotated = rect.rotate(-angle, expand=True, resample=Image.BICUBIC)
    layer.alpha_composite(rotated, (int(cx - rotated.width / 2), int(cy - rotated.height / 2)))

# --------------------------------------------------------------------------
# Drawing
# --------------------------------------------------------------------------

def make_background() -> Image.Image:
    top = hex_color("#C24C35")
    bottom = hex_color("#7A2318")
    width = SIZE * SS
    img = Image.new("RGB", (width, width), top)
    draw = ImageDraw.Draw(img)
    for y in range(width):
        t = (y / (width - 1)) ** 1.05
        color = tuple(round(top[i] + (bottom[i] - top[i]) * t) for i in range(3))
        draw.line([(0, y), (width - 1, y)], fill=color)
    return img.convert("RGBA")


def make_wreath() -> Image.Image:
    """Golden laurel wreath, open at the top."""
    layer = Image.new("RGBA", (SIZE * SS, SIZE * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    cx, cy = s(512), s(516)
    radius = s(330)

    start_deg, end_deg = -58.0, 238.0
    # Stems.
    bbox = [cx - radius, cy - radius, cx + radius, cy + radius]
    d.arc(bbox, start=start_deg, end=end_deg, fill=GOLD_DARK + (255,), width=int(s(9)))
    d.arc(bbox, start=start_deg + 1, end=end_deg - 1, fill=GOLD + (255,), width=int(s(4)))

    n_leaves = 26
    for i in range(n_leaves):
        frac = i / (n_leaves - 1)
        angle = start_deg + frac * (end_deg - start_deg)
        r = radius + (s(6) if i % 2 == 0 else -s(6))
        length = s(84 if i % 2 == 0 else 74)
        width = s(36 if i % 2 == 0 else 32)
        pts, a, b = leaf_polygon(cx, cy, r, angle, length, width)
        d.polygon(pts, fill=GOLD + (255,))
        # Highlight and vein give the leaves a gilded, embossed look.
        d.line([a, b], fill=GOLD_DARK + (190,), width=max(1, int(s(3))))

    # Small berries / dots along the wreath.
    for i in range(13):
        frac = i / 12
        angle = start_deg + 4 + frac * (end_deg - start_deg - 8)
        bx = cx + (radius - s(16)) * math.cos(math.radians(angle))
        by = cy + (radius - s(16)) * math.sin(math.radians(150 - angle))
        rr = s(7)
        d.ellipse([bx - rr, by - rr, bx + rr, by + rr], fill=GOLD_LIGHT + (255,))

    return layer


def main() -> None:
    base = make_background()

    # Warm glow behind the mascot.
    glow = Image.new("RGBA", (SIZE * SS, SIZE * SS), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse(
        [s(120), s(110), s(904), s(920)],
        fill=(224, 168, 61, 44),
    )
    glow = glow.filter(ImageFilter.GaussianBlur(s(40)))
    base = Image.alpha_composite(base, glow)

    # Wreath goes behind Milo.
    base = Image.alpha_composite(base, make_wreath())

    # ---- Mascot + helmet layer ------------------------------------------
    layer = Image.new("RGBA", (SIZE * SS, SIZE * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)

    box = s(600)
    ox = s(512) - box / 2
    oy = s(206)

    # Soft drop shadow of the tooth.
    shadow = Image.new("RGBA", layer.size, (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    sd.polygon(tooth_points(box / 100, ox, oy + s(26)), fill=(40, 18, 10, 120))
    shadow = shadow.filter(ImageFilter.GaussianBlur(s(22)))
    layer = Image.alpha_composite(layer, shadow)
    d = ImageDraw.Draw(layer)

    # Tooth body.
    tooth = tooth_points(box / 100, ox, oy)
    d.polygon(tooth, fill=IVORY + (255,))
    # Soft inner shading along the bottom.
    d.line(tooth + [tooth[0]], fill=(222, 200, 160, 255), width=int(s(5)), joint="curve")

    # ---- Roman helmet -----------------------------------------------------
    def ellipse_box(cx: float, cy: float, w: float, h: float):
        return [cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2]

    # Red fan-shaped crest.
    plume_w, plume_h = box * 0.10, box * 0.27
    for angle, offset, hfac, color in [
        (-26, -0.038, 0.80, TERRACOTTA),
        (26, 0.038, 0.80, TERRACOTTA),
        (0, 0.0, 1.0, TERRACOTTA_LIGHT),
    ]:
        paste_rotated_rect(
            layer,
            s(512) + offset * box,
            oy + box * 0.075,
            plume_w,
            plume_h * hfac,
            plume_w / 2,
            angle,
            color + (255,),
        )
    d = ImageDraw.Draw(layer)

    # Cheek guards.
    for cx, angle in [
        (ox + box * 0.262, 8),
        (ox + box * 0.738, -8),
    ]:
        gw, gh = box * 0.095, box * 0.19
        cy = oy + box * 0.30
        guard = Image.new("RGBA", (int(gw) + 2, int(gh) + 2), (0, 0, 0, 0))
        gdraw = ImageDraw.Draw(guard)
        gdraw.rounded_rectangle([0, 0, gw, gh], radius=gw * 0.35, fill=GOLD + (255,))
        gdraw.rounded_rectangle([0, gh * 0.55, gw, gh], radius=gw * 0.35, fill=BRONZE + (255,))
        rotated = guard.rotate(-angle, expand=True, resample=Image.BICUBIC)
        layer.alpha_composite(
            rotated,
            (int(cx - rotated.width / 2), int(cy - rotated.height / 2)),
        )
    d = ImageDraw.Draw(layer)

    # Gilded dome.
    dome_box = ellipse_box(s(512), oy + box * 0.205, box * 0.56, box * 0.27)
    d.ellipse(dome_box, fill=GOLD + (255,))
    # Highlight and shade bands for a metallic feel.
    d.ellipse(
        ellipse_box(s(512) - box * 0.07, oy + box * 0.175, box * 0.36, box * 0.12),
        fill=GOLD_LIGHT + (255,),
    )
    d.ellipse(
        ellipse_box(s(512) + box * 0.02, oy + box * 0.275, box * 0.50, box * 0.09),
        fill=BRONZE + (255,),
    )
    d.ellipse(dome_box, outline=BRONZE_DEEP + (200,), width=int(s(5)))

    # Brow band and rivets.
    band = ellipse_box(s(512), oy + box * 0.30, box * 0.60, box * 0.05)
    d.rounded_rectangle(band, radius=box * 0.025, fill=BRONZE_DEEP + (235,))
    for rx_frac in (0.40, 0.50, 0.60):
        cx = s(512) + (rx_frac - 0.5) * box
        rr = box * (0.023 if rx_frac == 0.5 else 0.017)
        cy = oy + box * 0.30
        d.ellipse([cx - rr, cy - rr, cx + rr, cy + rr], fill=GOLD_LIGHT + (255,))

    # Gold trim below the crest.
    trim = ellipse_box(s(512), oy + box * 0.128, box * 0.17, box * 0.045)
    d.rounded_rectangle(trim, radius=box * 0.022, fill=GOLD_LIGHT + (255,))

    # ---- Face -------------------------------------------------------------
    # Cheeks.
    for cx_frac in (0.30, 0.70):
        cx = ox + box * cx_frac
        cy = oy + box * 0.53
        rr = box * 0.06
        d.ellipse([cx - rr, cy - rr, cx + rr, cy + rr], fill=(255, 170, 160, 150))

    # Eyes.
    for cx_frac in (0.385, 0.615):
        cx = ox + box * cx_frac
        cy = oy + box * 0.41
        rx = box * 0.0425
        ry = box * 0.0525
        d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=INK + (255,))
        hr = box * 0.0155
        d.ellipse(
            [cx - rx * 0.35 - hr, cy - ry * 0.35 - hr, cx - rx * 0.35 + hr, cy - ry * 0.35 + hr],
            fill=(255, 255, 255, 255),
        )

    # Smile.
    smile_left = (ox + box * 0.39, oy + box * 0.535)
    smile_right = (ox + box * 0.61, oy + box * 0.535)
    smile_ctrl = (ox + box * 0.50, oy + box * 0.63)
    smile_pts = []
    for i in range(41):
        t = i / 40
        mt = 1 - t
        x = mt * mt * smile_left[0] + 2 * mt * t * smile_ctrl[0] + t * t * smile_right[0]
        y = mt * mt * smile_left[1] + 2 * mt * t * smile_ctrl[1] + t * t * smile_right[1]
        smile_pts.append((x, y))
    d.line(smile_pts, fill=INK + (255,), width=int(box * 0.024), joint="curve")
    for ex, ey in (smile_left, smile_right):
        rr = box * 0.012
        d.ellipse([ex - rr, ey - rr, ex + rr, ey + rr], fill=INK + (255,))

    # Sparkles (gold and ivory stars in the corners).
    for cx, cy, r, color in [
        (150, 160, 46, GOLD_LIGHT + (255,)),
        (880, 190, 36, (255, 255, 255, 235)),
        (148, 800, 34, (255, 255, 255, 225)),
        (884, 820, 42, GOLD_LIGHT + (255,)),
        (880, 500, 20, GOLD_LIGHT + (230,)),
        (136, 520, 18, GOLD_LIGHT + (220,)),
    ]:
        pts = star_points(s(cx), s(cy), s(r), inner=0.36, points=4)
        d.polygon(pts, fill=color)

    base = Image.alpha_composite(base, layer).convert("RGB")
    base = base.resize((SIZE, SIZE), Image.LANCZOS)

    OUT.parent.mkdir(parents=True, exist_ok=True)
    base.save(OUT, "PNG", optimize=True)
    print(f"Wrote {OUT} ({base.size[0]}x{base.size[1]})")


if __name__ == "__main__":
    main()
