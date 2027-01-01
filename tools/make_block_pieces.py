"""Generate the placeholder block pieces as GLB files (no dependencies).

Usage: python3 tools/make_block_pieces.py OUT_DIR

A piece fills one cell of the irregular grid (see Machi/levels/blocks/): X and
Y from -0.5 to 0.5, Z up from 0 to 1. Its four corners, counterclockwise from
-X -Y, either have a block or not; here a block is a cube over that quarter of
the cell. Faces on the cell's sides are left out, because the next cell's
piece continues there.

ground_*.glb are the same five cases for the ground, flat at Z 0, and cut
straight between the middles of the cell's sides instead of at the center.
border_*.glb reach half as far again, to show around a ground piece on top.
"""
import json
import os
import struct
import sys

PIECES = {
    "corner": (1, 0, 0, 0),
    "side": (1, 1, 0, 0),
    "diagonal": (1, 0, 1, 0),
    "notch": (1, 1, 1, 0),
    "full": (1, 1, 1, 1),
}
CORNERS = ((-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5))


def faces(filled):
    """Yields (normal, 4 points counterclockwise from outside)."""
    for i, (x, y) in enumerate(CORNERS):
        if not filled[i]:
            continue
        x0, x1 = min(x, 0), max(x, 0)
        y0, y1 = min(y, 0), max(y, 0)
        yield (0, 0, 1), ((x0, y0, 1), (x1, y0, 1), (x1, y1, 1), (x0, y1, 1))
        # Walls toward the empty neighbors, from the side's middle to the center.
        for j in ((i + 1) % 4, (i - 1) % 4):
            if filled[j]:
                continue
            nx = (CORNERS[j][0] > x) - (CORNERS[j][0] < x)
            ny = (CORNERS[j][1] > y) - (CORNERS[j][1] < y)
            a, b = ((0, y), (0, 0)) if nx else ((x, 0), (0, 0))
            # Seen from outside, a -> b must run counterclockwise around +Z.
            if (b[1] - a[1]) * nx - (b[0] - a[0]) * ny < 0:
                a, b = b, a
            yield (nx, ny, 0), ((*a, 0), (*b, 0), (*b, 1), (*a, 1))


def ground_faces(filled, reach):
    """Yields (normal, convex polygon counterclockwise from above).

    reach: how far along a side the ground goes from a filled corner (0 to 1).
    """
    def cut(i, j):  # on the side from filled corner i to empty corner j
        (ax, ay), (bx, by) = CORNERS[i], CORNERS[j]
        return (ax + (bx - ax) * reach, ay + (by - ay) * reach, 0)

    if filled == PIECES["diagonal"]:
        for i in (0, 2):
            yield (0, 0, 1), ((*CORNERS[i], 0), cut(i, (i + 1) % 4), cut(i, (i - 1) % 4))
        return
    outline = []
    for i in range(4):
        if filled[i]:
            outline.append((*CORNERS[i], 0))
        j = (i + 1) % 4
        if filled[i] and not filled[j]:
            outline.append(cut(i, j))
        elif filled[j] and not filled[i]:
            outline.append(cut(j, i))
    yield (0, 0, 1), outline


def glb(name, faces):
    positions, normals, uvs, indices = [], [], [], []
    for normal, points in faces:
        n = len(positions)
        positions += points
        normals += [normal] * len(points)
        if normal == (0, 0, 1):
            uvs += [(p[0] + 0.5, 0.5 - p[1]) for p in points]
        else:
            uvs += [(0, 1), (1, 1), (1, 0), (0, 0)]
        for i in range(1, len(points) - 1):
            indices += [n, n + i, n + i + 1]

    chunks, views, accessors = b"", [], []

    def add(data, target, **accessor):
        nonlocal chunks
        views.append({"buffer": 0, "byteOffset": len(chunks), "byteLength": len(data), "target": target})
        accessors.append({"bufferView": len(views) - 1, **accessor})
        chunks += data + b"\0" * (-len(data) % 4)

    def floats(rows):
        return b"".join(struct.pack("<%df" % len(r), *r) for r in rows)

    count = len(positions)
    add(floats(positions), 34962, componentType=5126, count=count, type="VEC3",
        min=[min(c) for c in zip(*positions)], max=[max(c) for c in zip(*positions)])
    add(floats(normals), 34962, componentType=5126, count=count, type="VEC3")
    add(floats(uvs), 34962, componentType=5126, count=count, type="VEC2")
    add(struct.pack("<%dH" % len(indices), *indices), 34963, componentType=5123,
        count=len(indices), type="SCALAR")
    doc = json.dumps({
        "asset": {"version": "2.0", "generator": "make_block_pieces.py"},
        "scene": 0,
        "scenes": [{"nodes": [0]}],
        "nodes": [{"mesh": 0, "name": name}],
        "meshes": [{"name": name, "primitives": [{
            "attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}, "indices": 3, "material": 0}]}],
        "materials": [{"name": "M_BLOCK"}],
        "buffers": [{"byteLength": len(chunks)}],
        "bufferViews": views,
        "accessors": accessors,
    }).encode()
    doc += b" " * (-len(doc) % 4)
    size = 12 + 8 + len(doc) + 8 + len(chunks)
    return (struct.pack("<4sII", b"glTF", 2, size) + struct.pack("<I4s", len(doc), b"JSON") + doc
            + struct.pack("<I4s", len(chunks), b"BIN\0") + chunks)


def main():
    out = sys.argv[1]
    for name, filled in PIECES.items():
        with open(os.path.join(out, name + ".glb"), "wb") as f:
            f.write(glb(name, faces(filled)))
        for prefix, reach in (("ground_", 0.5), ("border_", 0.75)):
            with open(os.path.join(out, prefix + name + ".glb"), "wb") as f:
                f.write(glb(prefix + name, ground_faces(filled, reach)))


main()
