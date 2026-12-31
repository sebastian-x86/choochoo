#!/usr/bin/env python3
"""Generates the train textures in Media/ (uncompressed 32-bit TGA, no dependencies).

Shapes are drawn in grey tones so the addon can tint them per state with SetVertexColor.
Coordinates use a 64x32 design grid (y down); the output is rendered at SCALE with
supersampling for smooth edges. Locomotive faces left (the train runs to the left).
"""
import math
import os
import struct

W, H = 64, 32
SCALE = 2
SS = 4

ROOF, BODY, BAND, FRAME, WHEEL, HUB, WINDOW = 0.62, 1.0, 0.8, 0.45, 0.3, 0.75, 0.18


def rect(x0, y0, x1, y1, g):
    return lambda x, y: g if x0 <= x < x1 and y0 <= y < y1 else None


def circle(cx, cy, r, g):
    return lambda x, y: g if (x - cx) ** 2 + (y - cy) ** 2 <= r * r else None


def rounded(x0, y0, x1, y1, r, g):
    def f(x, y):
        if not (x0 <= x < x1 and y0 <= y < y1):
            return None
        cx = min(max(x, x0 + r), x1 - r)
        cy = min(max(y, y0 + r), y1 - r)
        return g if (x - cx) ** 2 + (y - cy) ** 2 <= r * r else None
    return f


def triangle(p0, p1, p2, g):
    def side(a, b, x, y):
        return (b[0] - a[0]) * (y - a[1]) - (b[1] - a[1]) * (x - a[0])

    def f(x, y):
        s0, s1, s2 = side(p0, p1, x, y), side(p1, p2, x, y), side(p2, p0, x, y)
        inside = (s0 >= 0 and s1 >= 0 and s2 >= 0) or (s0 <= 0 and s1 <= 0 and s2 <= 0)
        return g if inside else None
    return f


def wheel(cx, cy, r):
    return [circle(cx, cy, r, WHEEL), circle(cx, cy, r * 0.35, HUB)]


WAGON = [
    rect(0, 19, 6, 21, FRAME),
    rect(58, 19, 64, 21, FRAME),
    rounded(3, 3, 61, 8, 2, ROOF),
    rect(5, 7, 59, 23, BODY),
    rect(5, 20, 59, 23, BAND),
    rect(8, 23, 56, 25, FRAME),
    *wheel(16, 27, 4.5),
    *wheel(48, 27, 4.5),
]

LOCO = [
    rect(58, 19, 64, 21, FRAME),
    triangle((0, 27), (7, 19), (7, 27), FRAME),
    rect(10, 9, 42, 23, BODY),
    circle(10, 16, 7, BODY),
    rect(5, 20, 42, 23, BAND),
    rect(12, 2, 19, 10, ROOF),
    rect(10, 1, 21, 3.5, ROOF),
    circle(29, 9.5, 3.5, ROOF),
    rect(40, 4, 60, 23, BODY),
    rect(38, 1, 62, 5, ROOF),
    rect(45, 7, 55, 13, WINDOW),
    rect(40, 20, 60, 23, BAND),
    rect(5, 23, 60, 25, FRAME),
    *wheel(10, 28, 3),
    *wheel(23, 27, 5),
    *wheel(36, 27, 5),
    *wheel(52, 28, 4),
]


def render(shapes):
    w, h = W * SCALE, H * SCALE
    out = bytearray()
    for py in range(h):
        for px in range(w):
            g_sum = a_sum = 0.0
            for sy in range(SS):
                for sx in range(SS):
                    x = (px + (sx + 0.5) / SS) / SCALE
                    y = (py + (sy + 0.5) / SS) / SCALE
                    g = None
                    for s in shapes:
                        v = s(x, y)
                        if v is not None:
                            g = v
                    if g is not None:
                        g_sum += g
                        a_sum += 1
            n = SS * SS
            alpha = a_sum / n
            grey = g_sum / a_sum if a_sum else 0
            v = int(round(grey * 255))
            out += bytes((v, v, v, int(round(alpha * 255))))  # BGRA
    return w, h, out


def write_tga(path, shapes):
    w, h, pixels = render(shapes)
    # type 2 (uncompressed true colour), 32 bpp, 8 alpha bits, origin top-left
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, w, h, 32, 0x28)
    with open(path, "wb") as f:
        f.write(header + pixels)
    print("wrote", path, w, "x", h)


if __name__ == "__main__":
    media = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Media")
    os.makedirs(media, exist_ok=True)
    write_tga(os.path.join(media, "Wagon.tga"), WAGON)
    write_tga(os.path.join(media, "Loco.tga"), LOCO)
