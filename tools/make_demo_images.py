"""Generate the public demo images used by LumaLeaf Viewer documentation.

Pillow and NumPy are build-time helpers only; nothing here is shipped inside
the application or linked by the image engine. Run from any directory:

    python tools/make_demo_images.py
"""

from __future__ import annotations

from pathlib import Path
import math
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "docs" / "samples"
OUT.mkdir(parents=True, exist_ok=True)


def lerp(a: tuple[int, int, int], b: tuple[int, int, int], t: float) -> tuple[int, int, int]:
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def vertical_gradient(
    size: tuple[int, int],
    top: tuple[int, int, int],
    bottom: tuple[int, int, int],
    *,
    gamma: float = 1.0,
) -> Image.Image:
    width, height = size
    t = np.linspace(0.0, 1.0, height, dtype=np.float32) ** gamma
    t = t[:, None, None]
    a = np.array(top, dtype=np.float32)[None, None, :]
    b = np.array(bottom, dtype=np.float32)[None, None, :]
    rows = np.repeat(a * (1.0 - t) + b * t, width, axis=1)
    return Image.fromarray(np.clip(rows + 0.5, 0, 255).astype(np.uint8), "RGB").convert("RGBA")


def leaf_path(
    base: tuple[float, float],
    tip: tuple[float, float],
    width: float,
    bend: float = 0.0,
    steps: int = 32,
) -> list[tuple[float, float]]:
    bx, by = base
    tx, ty = tip
    dx, dy = tx - bx, ty - by
    length = math.hypot(dx, dy) or 1.0
    nx, ny = -dy / length, dx / length
    left: list[tuple[float, float]] = []
    right: list[tuple[float, float]] = []
    for index in range(steps + 1):
        t = index / steps
        half = width * (math.sin(math.pi * t) ** 0.82) * (1.0 - 0.22 * t)
        half = max(0.0, half)
        cx = bx + dx * t + nx * bend * math.sin(math.pi * t)
        cy = by + dy * t + ny * bend * math.sin(math.pi * t)
        left.append((cx + nx * half, cy + ny * half))
        right.append((cx - nx * half, cy - ny * half))
    return left + right[::-1]


def draw_leaf(
    draw: ImageDraw.ImageDraw,
    scale: float,
    base: tuple[float, float],
    tip: tuple[float, float],
    width: float,
    fill: tuple[int, int, int, int],
    vein: tuple[int, int, int, int] | None = None,
    bend: float = 0.0,
    side_veins: bool = True,
) -> None:
    polygon = [(x * scale, y * scale) for x, y in leaf_path(base, tip, width, bend)]
    draw.polygon(polygon, fill=fill)
    if vein is None:
        return
    bx, by = base
    tx, ty = tip
    dx, dy = tx - bx, ty - by
    length = math.hypot(dx, dy) or 1.0
    nx, ny = -dy / length, dx / length
    vein_points: list[tuple[float, float]] = []
    for index in range(21):
        t = 0.04 + 0.80 * index / 20
        cx = bx + dx * t + nx * bend * math.sin(math.pi * t)
        cy = by + dy * t + ny * bend * math.sin(math.pi * t)
        vein_points.append((cx * scale, cy * scale))
    draw.line(vein_points, fill=vein, width=max(1, int(2.1 * scale)), joint="curve")
    if not side_veins:
        return
    for t in (0.24, 0.42, 0.60, 0.75):
        cx = bx + dx * t + nx * bend * math.sin(math.pi * t)
        cy = by + dy * t + ny * bend * math.sin(math.pi * t)
        half = width * (math.sin(math.pi * t) ** 0.82) * (1.0 - 0.22 * t) * 0.70
        for side in (-1, 1):
            ex = cx + dx / length * half * 0.9 + nx * half * side
            ey = cy + dy / length * half * 0.9 + ny * half * side
            draw.line(
                [(cx * scale, cy * scale), (ex * scale, ey * scale)],
                fill=vein[:3] + (max(25, vein[3] // 2),),
                width=max(1, int(1.0 * scale)),
            )


def draw_stem(
    draw: ImageDraw.ImageDraw,
    scale: float,
    start: tuple[float, float],
    control: tuple[float, float],
    end: tuple[float, float],
    width: float,
    fill: tuple[int, int, int, int],
) -> list[tuple[float, float]]:
    points: list[tuple[float, float]] = []
    for index in range(41):
        t = index / 40
        x = (1 - t) ** 2 * start[0] + 2 * (1 - t) * t * control[0] + t * t * end[0]
        y = (1 - t) ** 2 * start[1] + 2 * (1 - t) * t * control[1] + t * t * end[1]
        points.append((x, y))
    scaled = [(x * scale, y * scale) for x, y in points]
    draw.line(scaled, fill=fill, width=max(1, int(width * scale)), joint="curve")
    return points


def make_strelitzia() -> None:
    width, height, scale = 1600, 1000, 2
    w, h = width * scale, height * scale

    # Dawn sky, from warm apricot to misty eucalyptus.
    sky = vertical_gradient((w, h), (250, 220, 190), (189, 218, 210), gamma=0.86)
    canvas = sky.convert("RGBA")

    # Soft solar halo built as blurred translucent ellipses.
    halo = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    halo_draw = ImageDraw.Draw(halo)
    for radius, alpha in ((360, 18), (250, 26), (168, 42)):
        halo_draw.ellipse(
            (
                (1110 - radius) * scale,
                (286 - radius) * scale,
                (1110 + radius) * scale,
                (286 + radius) * scale,
            ),
            fill=(255, 237, 191, alpha),
        )
    halo = halo.filter(ImageFilter.GaussianBlur(34 * scale))
    canvas = Image.alpha_composite(canvas, halo)
    draw = ImageDraw.Draw(canvas)
    sun_x, sun_y, sun_r = 1110, 286, 112
    draw.ellipse(
        (
            (sun_x - sun_r) * scale,
            (sun_y - sun_r) * scale,
            (sun_x + sun_r) * scale,
            (sun_y + sun_r) * scale,
        ),
        fill=(255, 239, 192, 255),
    )
    # Inner tint makes the disc feel printed rather than flat.
    draw.ellipse(
        (
            (sun_x - sun_r * 0.66) * scale,
            (sun_y - sun_r * 0.70) * scale,
            (sun_x + sun_r * 0.60) * scale,
            (sun_y + sun_r * 0.62) * scale,
        ),
        fill=(255, 224, 157, 130),
    )

    # Thin, drifting clouds.
    clouds = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    cd = ImageDraw.Draw(clouds)
    for cx, cy, length, thickness, alpha in (
        (350, 228, 190, 18, 92),
        (465, 214, 138, 15, 68),
        (500, 238, 220, 14, 54),
        (800, 155, 132, 10, 46),
        (1260, 170, 180, 11, 42),
        (1340, 186, 110, 8, 34),
    ):
        cd.rounded_rectangle(
            ((cx - length) * scale, (cy - thickness) * scale, (cx + length) * scale, (cy + thickness) * scale),
            radius=int(thickness * scale),
            fill=(255, 246, 231, alpha),
        )
    clouds = clouds.filter(ImageFilter.GaussianBlur(5 * scale))
    canvas = Image.alpha_composite(canvas, clouds)
    draw = ImageDraw.Draw(canvas)

    # Distant ridge.
    far_ridge = [
        (0, 528), (0, 462), (120, 420), (238, 448), (392, 370), (520, 438),
        (642, 392), (768, 446), (905, 372), (1048, 444), (1180, 408),
        (1310, 466), (1438, 398), (1600, 454), (1600, 560),
    ]
    draw.polygon([(x * scale, y * scale) for x, y in far_ridge], fill=(126, 165, 158, 255))
    # A lighter kissed-by-light facet on the far ridge.
    draw.polygon(
        [(x * scale, y * scale) for x, y in [(0, 462), (120, 420), (238, 448), (180, 496), (0, 512)]],
        fill=(166, 197, 185, 150),
    )
    draw.polygon(
        [(x * scale, y * scale) for x, y in [(642, 392), (768, 446), (905, 372), (836, 446), (694, 448)]],
        fill=(165, 191, 179, 105),
    )
    # Mid ridge.
    mid_ridge = [
        (0, 580), (0, 500), (170, 462), (320, 512), (500, 446), (650, 510),
        (810, 468), (960, 520), (1100, 480), (1280, 526), (1450, 466),
        (1600, 520), (1600, 610),
    ]
    draw.polygon([(x * scale, y * scale) for x, y in mid_ridge], fill=(72, 127, 120, 255))
    draw.polygon(
        [(x * scale, y * scale) for x, y in [(500, 446), (650, 510), (580, 538), (474, 522), (452, 492)]],
        fill=(106, 150, 137, 135),
    )
    draw.polygon(
        [(x * scale, y * scale) for x, y in [(1450, 466), (1600, 520), (1600, 560), (1494, 538), (1400, 500)]],
        fill=(108, 150, 137, 105),
    )

    # Water: extend the gradient to the bottom edge so no sky colour peeks
    # through between the reflections and the near shore.
    water = vertical_gradient((w, 480 * scale), (94, 151, 148), (22, 77, 86), gamma=0.90)
    canvas.paste(water, (0, 520 * scale))
    draw = ImageDraw.Draw(canvas, "RGBA")
    for depth in range(24):
        t = depth / 23
        y = 538 + t * 216
        spread = 34 + t * 185
        shimmer_alpha = int(92 * (1 - t * 0.68))
        shimmer_width = 22 + t * 38
        drift = math.sin(depth * 1.7) * 12
        cx = 1108 + math.sin(depth * 0.9 + 0.8) * (10 + t * 20)
        draw.rounded_rectangle(
            ((cx - spread + drift - shimmer_width) * scale, y * scale, (cx + spread + drift + shimmer_width * 0.55) * scale, (y + 4 + t * 2) * scale),
            radius=int(3 * scale),
            fill=(255, 219, 160, shimmer_alpha),
        )
    for row in range(5):
        y = 590 + row * 33
        for column in range(7):
            x = 250 + column * 150 + math.sin(row * 1.8 + column) * 44
            length = 32 + ((row * 7 + column * 3) % 5) * 9
            draw.rounded_rectangle(
                ((x - length) * scale, y * scale, (x + length) * scale, (y + 2.5) * scale),
                radius=int(2 * scale),
                fill=(201, 230, 218, 22),
            )

    # Near shore with a gently rolling silhouette.
    shore = [
        (0, 1000), (0, 886), (144, 862), (295, 880), (438, 866), (602, 904),
        (772, 920), (944, 892), (1114, 904), (1290, 928), (1452, 886),
        (1600, 860), (1600, 1000),
    ]
    draw.polygon([(x * scale, y * scale) for x, y in shore], fill=(20, 66, 61, 255))
    draw.line(
        [(x * scale, y * scale) for x, y in shore[1:-1]],
        fill=(67, 125, 109, 180),
        width=int(2.5 * scale),
        joint="curve",
    )

    # Birds: small, distant, and quiet.
    for bx, by, size in ((840, 256, 11), (878, 238, 8), (808, 224, 7), (1310, 320, 8), (720, 202, 5)):
        draw.line(
            [((bx - size) * scale, (by + 2) * scale), (bx * scale, (by - 2) * scale), ((bx + size) * scale, (by + 2) * scale)],
            fill=(58, 88, 86, 178),
            width=int(1.8 * scale),
            joint="curve",
        )

    # Back layer of leaves: softer and lighter, close to the water.
    draw_leaf(draw, scale, (170, 1010), (365, 760), 57, (35, 104, 89, 255), (96, 160, 141, 95), -14)
    draw_leaf(draw, scale, (1500, 1000), (1300, 790), 58, (27, 88, 79, 255), (91, 148, 134, 80), 12)

    # Main left plant: curving stem plus five overlapping leaves.
    draw_stem(draw, scale, (142, 1060), (72, 810), (300, 602), 10, (18, 69, 62, 255))
    draw_stem(draw, scale, (206, 1020), (172, 760), (122, 606), 6, (25, 84, 73, 255))
    draw_stem(draw, scale, (260, 1030), (360, 824), (492, 742), 6, (22, 80, 69, 255))
    draw_leaf(draw, scale, (270, 640), (630, 430), 77, (29, 104, 87, 255), (146, 206, 182, 150), 22)
    draw_leaf(draw, scale, (212, 750), (42, 562), 70, (35, 112, 94, 255), (160, 213, 190, 135), -18)
    draw_leaf(draw, scale, (178, 882), (486, 728), 64, (25, 96, 82, 255), (146, 199, 178, 125), 14)
    draw_leaf(draw, scale, (162, 1006), (432, 922), 71, (21, 84, 73, 255), (126, 180, 160, 110), -8)
    draw_leaf(draw, scale, (112, 994), (34, 790), 54, (30, 105, 88, 255), (137, 192, 170, 110), 10)
    draw_leaf(draw, scale, (120, 618), (204, 434), 34, (48, 126, 107, 248), (170, 217, 194, 130), 8)

    # Right plant: darker silhouette to frame the composition.
    draw_stem(draw, scale, (1548, 1060), (1566, 842), (1402, 650), 10, (14, 58, 54, 255))
    draw_stem(draw, scale, (1556, 1008), (1510, 806), (1496, 710), 6, (18, 69, 62, 255))
    draw_stem(draw, scale, (1484, 1010), (1370, 880), (1272, 816), 6, (14, 60, 55, 255))
    draw_leaf(draw, scale, (1422, 694), (1168, 512), 74, (20, 82, 73, 255), (92, 155, 137, 125), -16)
    draw_leaf(draw, scale, (1470, 794), (1682, 608), 66, (22, 90, 79, 255), (94, 157, 138, 110), 14)
    draw_leaf(draw, scale, (1484, 992), (1150, 868), 83, (15, 64, 59, 255), (78, 139, 123, 105), 16)
    draw_leaf(draw, scale, (1540, 982), (1462, 750), 58, (26, 101, 88, 255), (112, 174, 153, 120), -10)
    draw_leaf(draw, scale, (1320, 1010), (1186, 952), 39, (27, 97, 85, 246), (117, 175, 155, 100), -6)

    # A few warm seed highlights among the foreground growth.
    rng = random.Random(41)
    for index in range(18):
        x = 70 + rng.random() * 250
        y = 842 + rng.random() * 125
        radius = 2.6 + rng.random() * 2.4
        draw.ellipse(
            ((x - radius) * scale, (y - radius) * scale, (x + radius) * scale, (y + radius) * scale),
            fill=(236, 178, 107, 150 if index % 2 == 0 else 95),
        )
    for index in range(11):
        x = 1390 + rng.random() * 180
        y = 836 + rng.random() * 130
        radius = 2.0 + rng.random() * 2.0
        draw.ellipse(
            ((x - radius) * scale, (y - radius) * scale, (x + radius) * scale, (y + radius) * scale),
            fill=(238, 186, 120, 130),
        )

    # Slight warm vignette on the lower corners.
    vignette = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    vd = ImageDraw.Draw(vignette)
    vd.ellipse((-320 * scale, 220 * scale, 520 * scale, 1280 * scale), fill=(9, 38, 36, 50))
    vd.ellipse((1150 * scale, 270 * scale, 1980 * scale, 1300 * scale), fill=(9, 38, 36, 52))
    vignette = vignette.filter(ImageFilter.GaussianBlur(90 * scale))
    canvas = Image.alpha_composite(canvas, vignette)

    final = canvas.convert("RGB").resize((width, height), Image.Resampling.LANCZOS)
    final.save(OUT / "strelitzia.png", optimize=True)


def make_alpha_bloom() -> None:
    width, height, scale = 1200, 900, 2
    w, h = width * scale, height * scale
    canvas = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    center = (600, 438)

    # Translucent radial petals overlap so the checkerboard stays visible.
    petals = (
        (-82, 360, 146, (27, 124, 103, 172), 20),
        (-32, 356, 158, (37, 144, 121, 164), -18),
        (18, 342, 148, (49, 160, 135, 164), 8),
        (68, 330, 142, (66, 173, 147, 158), 24),
        (118, 280, 128, (92, 187, 161, 148), -14),
        (158, 236, 112, (247, 175, 103, 160), 12),
    )
    for angle, length, breadth, fill, bend in petals:
        rad = math.radians(angle - 90)
        tip = (center[0] + math.cos(rad) * length, center[1] + math.sin(rad) * length)
        layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        draw = ImageDraw.Draw(layer)
        draw_leaf(
            draw,
            scale,
            center,
            tip,
            breadth,
            fill,
            (255, 255, 255, 86),
            bend,
            side_veins=False,
        )
        canvas = Image.alpha_composite(canvas, layer)

    for radius, alpha in ((108, 58), (74, 74), (42, 120), (15, 220)):
        layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        draw = ImageDraw.Draw(layer)
        colour = (58, 91, 83, alpha) if radius == 15 else (255, 211, 132, alpha)
        draw.ellipse(
            ((center[0] - radius) * scale, (center[1] - radius) * scale, (center[0] + radius) * scale, (center[1] + radius) * scale),
            fill=colour,
        )
        canvas = Image.alpha_composite(canvas, layer)

    # A few floating translucent seeds.
    rng = random.Random(77)
    for index in range(16):
        layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        ad = ImageDraw.Draw(layer)
        x = 250 + rng.random() * 700
        y = 140 + rng.random() * 650
        radius = 5 + rng.random() * 12
        ad.ellipse(
            ((x - radius) * scale, (y - radius) * scale, (x + radius) * scale, (y + radius) * scale),
            fill=(89, 177, 151, 58) if index % 3 else (247, 189, 123, 72),
        )
        layer = layer.filter(ImageFilter.GaussianBlur(2.2 * scale))
        canvas = Image.alpha_composite(canvas, layer)
    final = canvas.resize((width, height), Image.Resampling.LANCZOS)
    final.save(OUT / "alpha-bloom.png", optimize=True)


if __name__ == "__main__":
    make_strelitzia()
    make_alpha_bloom()
    print(f"Wrote demo images to {OUT}")
