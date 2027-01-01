"""Generate the speech bubbles' images for the Defold GUI (no dependencies).

Usage: python3 tools/make_bubble_images.py Machi/assets/ui

White shapes that dialog.gui tints: bubble_box.png (rounded; its corners are
the 9-slice margins in dialog.gui), bubble_tail.png and bubble_arrow.png.
"""
import math
import struct
import sys
import zlib

SAMPLES = 8


def box(w, h, r):
    def inside(x, y):
        dx = max(r - x, x - (w - r), 0)
        dy = max(r - y, y - (h - r), 0)
        return math.hypot(dx, dy) <= r
    return w, h, inside


def tail(w, h):  # pointing down
    return w, h, lambda x, y: abs(x - w / 2) <= w / 2 * (1 - y / h)


def arrow(w, h):  # pointing right
    return w, h, lambda x, y: abs(y - h / 2) <= h / 2 * (1 - x / w)


def write_png(path, shape):
    w, h, inside = shape
    data = bytearray()
    for y in range(h):
        data.append(0)
        for x in range(w):
            hits = sum(inside(x + (i + 0.5) / SAMPLES, y + (j + 0.5) / SAMPLES)
                       for i in range(SAMPLES) for j in range(SAMPLES))
            data += bytes((255, 255, 255, round(255 * hits / SAMPLES ** 2)))

    def chunk(kind, body):
        return (struct.pack(">I", len(body)) + kind + body
                + struct.pack(">I", zlib.crc32(kind + body)))
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n"
                + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(bytes(data), 9))
                + chunk(b"IEND", b""))


out = sys.argv[1]
write_png(out + "/bubble_box.png", box(48, 48, 14))
write_png(out + "/bubble_tail.png", tail(24, 15))
write_png(out + "/bubble_arrow.png", arrow(13, 20))
