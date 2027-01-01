# SPDX-License-Identifier: GPL-3.0-only
"""Generate the new numeric typefaces, clock textures and the web type specimen.
Run with Python 3, pillow, shapely, numpy and lupa (Lua 5.3).
"""

import struct
import zlib
from math import cos, pi, sin
from pathlib import Path

import numpy as np
from lupa.lua53 import LuaRuntime
from PIL import Image, ImageDraw
from shapely.affinity import affine_transform, scale, translate
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import unary_union as union

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "package"
chars = "0123456789-:"


def tube(lines, w):
    return union([LineString(p).buffer(w / 2) for p in lines])


def circle(x, y, r):
    return Point(x, y).buffer(r)


def colon(r):
    return union([circle(30, 34, r), circle(30, 66, r)])


def paths(name):
    glyphs = LuaRuntime().execute((OUT / name).read_text()).glyphs
    return [
        [[(p[j], p[j + 1]) for j in range(1, len(p), 2)] for p in glyphs[ch].values()] for ch in chars
    ]


light = paths("tide-light.lua")
double = paths("tide.lua")


def outline(i, lines, width, sx, sy, x):
    shape = scale(tube(lines[i], width), sx, sy, origin=(0, 0))
    return translate(shape, 30 if i == 11 else x, 3)


# Two variations use the light face as their skeleton, inset for broad strokes.
def skeleton(i):
    return [LineString([(9 + x * 42 / 54, 8 + y * 84 / 158) for x, y in path]) for path in light[i]]


def broken(i):
    if i == 11:
        return colon(5)
    # Break the centreline before adding the round caps. A small bubble
    # sits in each opening. Keep the junctions of 4, 6, 8 and 9 intact.
    anchors = [
        [(9, 35), (51, 65)],
        [(33, 47)],
        [(31, 53)],
        [(51, 26), (51, 73)],
        [(25, 35)],
        [(11, 27), (51, 68)],
        [(9, 29), (51, 68)],
        [(36, 52)],
        [(10, 27), (51, 70)],
        [(9, 31), (51, 71)],
        [],
    ]
    spine = union(skeleton(i))
    bubbles = [spine.interpolate(spine.project(Point(x, y))) for x, y in anchors[i]]
    gaps = union([pt.buffer(12) for pt in bubbles])
    ink = spine.difference(gaps).buffer(5.5)
    return union([ink] + [pt.buffer(3.1) for pt in bubbles])


# Broad, clipped varsity strokes, with a pair of cuts at the foot.
def varsity(i):
    if i == 11:
        return union([box(25, 28, 35, 38), box(25, 62, 35, 72)])
    runs = [
        [[(20, 9), (41, 9), (48, 16), (48, 84), (41, 91), (20, 91), (12, 83), (12, 17), (20, 9)]],
        [[(14, 19), (29, 9), (34, 9), (34, 91)], [(13, 91), (51, 91)]],
        [[(12, 27), (12, 16), (19, 9), (41, 9), (48, 16), (48, 37), (12, 70), (12, 91), (51, 91)]],
        [
            [(10, 9), (42, 9), (48, 15), (48, 38), (38, 48), (48, 58), (48, 84), (41, 91), (10, 91)],
            [(20, 48), (38, 48)],
        ],
        [[(13, 9), (10, 59), (53, 59)], [(41, 24), (41, 98)]],
        [[(52, 9), (13, 9), (13, 45), (40, 45), (48, 53), (48, 83), (40, 91), (9, 91)]],
        [
            [
                (47, 9),
                (26, 9),
                (12, 23),
                (12, 84),
                (19, 91),
                (41, 91),
                (48, 84),
                (48, 53),
                (41, 46),
                (13, 46),
            ]
        ],
        [[(11, 24), (11, 9), (49, 9), (49, 24), (25, 72), (25, 98)]],
        [
            [
                (20, 9),
                (40, 9),
                (48, 17),
                (48, 38),
                (38, 48),
                (48, 58),
                (48, 83),
                (40, 91),
                (20, 91),
                (12, 83),
                (12, 58),
                (22, 48),
                (12, 38),
                (12, 17),
                (20, 9),
            ],
            [(22, 48), (38, 48)],
        ],
        [
            [
                (12, 91),
                (34, 91),
                (48, 77),
                (48, 16),
                (41, 9),
                (19, 9),
                (12, 16),
                (12, 47),
                (19, 54),
                (47, 54),
            ]
        ],
        [[(9, 50), (51, 50)]],
    ]
    body = union([LineString(run).buffer(7.5, cap_style=2, join_style=3) for run in runs[i]])
    body = body.difference(union([box(0, 69, 60, 72), box(0, 76, 60, 78)]))
    return affine_transform(body, [0.92, -0.075, 0, 1, 6, 0])


def dots(i):
    if i == 11:
        return colon(5)
    # Beads follow each stroke. The size wave travels along the curve.
    beads = []
    for line in skeleton(i):
        n = round(line.length / 6.8)
        for j in range(n + (not line.is_closed)):
            pos = line.interpolate(j / n, normalized=True)
            phase = 2 * pi * j / n
            radius = 2.47 + 0.90 * cos(phase * 2) + 0.27 * sin(phase * 3)
            beads.append(pos.buffer(radius))
    return union(beads)


def facet(i):
    if i == 11:
        return union([Point(30, y).buffer(5, quad_segs=1) for y in (34, 66)])
    # A narrow hexagonal cell, pointed shoulders and an asymmetric waist.
    crown = [(30, 6), (51, 22), (51, 78), (30, 94), (9, 78), (9, 22), (30, 6)]
    upper = [(30, 6), (50, 21), (50, 36), (30, 49), (10, 36), (10, 21), (30, 6)]
    lower = [(30, 49), (52, 63), (52, 78), (30, 94), (8, 78), (8, 63), (30, 49)]
    runs = [
        [crown],
        [[(11, 26), (34, 7), (34, 94)]],
        [[(8, 22), (30, 6), (51, 22), (51, 39), (9, 77), (9, 91), (53, 91)]],
        [[(7, 9), (51, 9), (25, 44), (51, 60), (51, 78), (30, 94), (7, 78)]],
        [[(37, 7), (7, 61), (55, 61)], [(40, 39), (40, 95)]],
        [[(53, 9), (12, 9), (9, 43), (30, 38), (51, 55), (51, 78), (30, 94), (8, 78)]],
        [lower, [(8, 64), (8, 47), (39, 6)]],
        [[(6, 9), (53, 9), (22, 59), (22, 95)]],
        [upper, lower],
        [upper, [(50, 35), (50, 53), (19, 94)]],
        [[(8, 50), (52, 50)]],
    ]
    return union(
        [LineString(run).buffer(4.7, cap_style=2, join_style=2, mitre_limit=1.35) for run in runs[i]]
    )


segments = [
    "abcdef",
    "bc",
    "abged",
    "abgcd",
    "fgbc",
    "afgcd",
    "afgecd",
    "abc",
    "abcdefg",
    "abfgcd",
    "g",
]


def digital(i):
    if i == 11:
        return union([box(25, 29, 35, 39), box(25, 61, 35, 71)])

    def bar(a, b):
        x, y = a
        u, v = b
        l = ((u - x) ** 2 + (v - y) ** 2) ** 0.5
        dx, dy = (u - x) / l, (v - y) / l
        return Polygon(
            [
                (x + dx * s - dy * r, y + dy * s + dx * r)
                for s, r in [(1, 0), (7, -6), (l - 7, -6), (l - 1, 0), (l - 7, 6), (7, 6)]
            ]
        )

    xy = [(8, 7), (52, 7), (8, 50), (52, 50), (8, 93), (52, 93)]
    pts = [(0, 1), (1, 3), (3, 5), (4, 5), (2, 4), (0, 2), (2, 3)]
    return union([bar(xy[a], xy[b]) for key, (a, b) in zip("abcdefg", pts) if key in segments[i]])


def raster(shape, w=60, h=100, factor=1):
    k = 4 * factor
    img = Image.new("L", (w * k, h * k))
    draw = ImageDraw.Draw(img)

    def pts(poly):
        return [((x - 30 + w / 2) * k, (y - 50 + h / 2) * k) for x, y in poly.coords]

    def polygons(sh):
        if sh.geom_type == "Polygon":
            yield sh
        elif hasattr(sh, "geoms"):
            for item in sh.geoms:
                yield from polygons(item)

    for poly in sorted(polygons(shape), key=lambda p: -Polygon(p.exterior).area):
        draw.polygon(pts(poly.exterior), fill=255)
        for ring in poly.interiors:
            draw.polygon(pts(ring), fill=0)
    return img.resize((w * factor, h * factor), Image.Resampling.LANCZOS)


def pack(face, shapes, overlay=False):
    blob = bytearray()
    for i, shape in enumerate(shapes):
        w = 14 if i == 11 else 64
        a = np.asarray(raster(shape, w, 106), dtype=float) / 255
        # Line mode has a black backdrop. Preblend the translucent ink in RGB565.
        strength = 1 if overlay else [0, 0, 0.36, 0.31, 0.24, 0.32, 0.28][face]
        r, g, b = [np.rint(a * peak * strength).astype("<u2") for peak in (12, 49, 27)]
        data = zlib.compress(((r << 11) | (g << 5) | b).astype("<u2").tobytes(), 9)
        blob += struct.pack("<H", len(data)) + data
    prefix = "overlay" if overlay else "face"
    (OUT / "font" / f"{prefix}{face}.bin").write_bytes(blob)


def build():
    faces = [
        lambda i: outline(i, light, 3, 1, 0.6, 3),
        lambda i: outline(i, double, 5, 0.8, 1, 2),
        broken,
        varsity,
        digital,
        dots,
        facet,
    ]
    strip = Image.new("RGBA", (320, 112 * len(faces)))
    for f, fn in enumerate(faces):
        shapes = [fn(i) for i in range(12)]
        if f >= 2:
            pack(f, shapes)
            pack(f, shapes, True)
        for j, x in zip("20:38", [10, 80, 152, 180, 250]):
            i = chars.index(j)
            mask = raster(shapes[i], 16 if i == 11 else 64, 106)
            strip.paste((139, 229, 236, 255), (x, 112 * f + 3, x + mask.width, 112 * f + 3 + 106), mask)
    strip.save(OUT / "clock-faces.png", optimize=True)


if __name__ == "__main__":
    build()
